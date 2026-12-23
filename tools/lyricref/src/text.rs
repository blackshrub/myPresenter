//! Lyrics text to comparable words. A word keeps what was typed (`text`) and gets a `key` that is
//! equal for spellings that mean the same: case, apostrophes and elisions (s'mua = semua,
//! t'rima = terima, 'Kau = Engkau). The case of a pronoun (kasih-Mu vs kasihmu) is kept apart in
//! `divine`, because there it changes the meaning.

#[derive(Clone, Debug)]
pub struct Word {
    pub text: String,
    pub key: String,
    /// Some(true): written as God's pronoun (-Mu, -Nya, mid-line Dia/Kau); Some(false): lowercase;
    /// None: not a pronoun form, or the case says nothing (ALL CAPS, start of a line).
    pub divine: Option<bool>,
    /// Index of the source line the word came from.
    pub line: usize,
}

const MARKERS: &[&str] = &[
    "reff",
    "ref",
    "refrain",
    "chorus",
    "verse",
    "bridge",
    "coda",
    "interlude",
    "prechorus",
    "pre-chorus",
    "ulangi",
    "intro",
    "outro",
    "tag",
    "repeat",
    "kembali",
    "ke",
    "bait",
    "end",
];

/// Splits lyrics into lines of words. `drop_translation`: lines wholly in parentheses are
/// Indonesian translation lines of an English song; they are returned apart, not compared.
pub fn lines(text: &str, drop_translation: bool) -> (Vec<Vec<String>>, Vec<String>) {
    let mut out = Vec::new();
    let mut translation = Vec::new();
    for raw in text.lines() {
        let line: String = raw
            .chars()
            .map(|c| match c {
                '\u{2019}' | '\u{2018}' | '\u{2032}' | '`' | '\u{b4}' => '\'',
                '\u{a0}' => ' ',
                c => c,
            })
            .collect();
        let t = line.trim();
        if t.is_empty() {
            continue;
        }
        if t.split_whitespace().all(is_chord) {
            continue; // chord sheets: "C/E   F   G", "| C  •  • |"
        }
        if drop_translation && t.starts_with('(') && t.ends_with(')') {
            translation.push(t.to_owned());
            continue;
        }
        let words: Vec<String> = t
            .split(|c: char| !(c.is_alphanumeric() || c == '\'' || c == '-'))
            .map(|w| w.trim_matches(|c| c == '-' || c == '\'').to_owned())
            .map(|w| {
                if w.ends_with('\'') {
                    w.trim_end_matches('\'').to_owned()
                } else {
                    w
                }
            })
            .filter(|w| !w.is_empty())
            .collect();
        // a line with only markers ("Reff:", "Verse 2", "(2x)", "Kembali ke Reff") is no lyric
        let is_marker = |w: &str| {
            let l = w.to_lowercase();
            MARKERS.contains(&l.as_str()) || l.chars().all(|c| c.is_ascii_digit())
        };
        if words.iter().all(|w| is_marker(w) || is_repeat(w)) {
            continue;
        }
        let mut words: Vec<String> = words
            .into_iter()
            .filter(|w| !is_repeat(w) && !w.chars().all(|c| c.is_ascii_digit()))
            .collect();
        // "Reff: Haleluya ..." and "Chorus: ..."
        if t.contains(':') && words.first().is_some_and(|w| is_marker(w)) {
            let colon_word = t.split(':').next().unwrap_or("").split_whitespace().count();
            words.drain(..colon_word.min(words.len()));
        }
        if !words.is_empty() {
            out.push(words);
        }
    }
    (out, translation)
}

fn is_chord(w: &str) -> bool {
    if w.chars().all(|c| "|•-.:/x".contains(c)) {
        return true;
    }
    w.split('/').all(|part| {
        let mut c = part.chars().peekable();
        if !c.next().is_some_and(|r| ('A'..='G').contains(&r)) {
            return false;
        }
        c.next_if(|&x| x == '#' || x == 'b');
        let rest: String = c.collect();
        let q = ["maj", "min", "sus", "dim", "aug", "add", "m", ""]
            .iter()
            .find(|q| rest.starts_with(*q))
            .unwrap_or(&"");
        rest[q.len()..].chars().all(|d| d.is_ascii_digit())
    })
}

fn is_repeat(w: &str) -> bool {
    let l = w.to_lowercase();
    let digits = l.trim_start_matches('x').trim_end_matches('x');
    l.contains('x')
        && l.len() > 1
        && !digits.is_empty()
        && digits.chars().all(|c| c.is_ascii_digit())
}

/// Lines of words to comparable words; `line_base` numbers the lines.
pub fn words(lines: &[Vec<String>], line_base: usize) -> Vec<Word> {
    let mut out = Vec::new();
    for (li, line) in lines.iter().enumerate() {
        for (wi, w) in line.iter().enumerate() {
            out.push(Word {
                key: key(w),
                divine: divine(w, wi == 0),
                text: w.clone(),
                line: line_base + li,
            });
        }
    }
    out
}

pub fn key(w: &str) -> String {
    let l: String = w
        .to_lowercase()
        .chars()
        .filter(|c| *c != '\'' && *c != '-')
        .collect();
    let l = match l.as_str() {
        "engkau" => "kau".to_owned(),
        "aku" => "ku".to_owned(),
        "akan" => "kan".to_owned(),
        "untuk" => "tuk".to_owned(),
        _ => l,
    };
    // the schwa that hurried typing and elisions drop: semua/s'mua, terima/t'rima, Yesus/Ysus
    let c: Vec<char> = l.chars().collect();
    let cons = |c: char| c.is_alphabetic() && !"aeiou".contains(c);
    let mut k = String::with_capacity(l.len());
    for (i, &ch) in c.iter().enumerate() {
        let schwa = ch == 'e' && i > 0 && i + 1 < c.len() && cons(c[i - 1]) && cons(c[i + 1]);
        if !schwa {
            k.push(ch);
        }
    }
    k
}

const SUFFIXES: &[&str] = &["Nya", "Mu", "Ku"];
const ALONE: &[&str] = &["kau", "engkau", "dia", "mu", "nya", "ku"];

fn divine(w: &str, line_start: bool) -> Option<bool> {
    let letters: Vec<char> = w.chars().filter(|c| c.is_alphabetic()).collect();
    if letters.len() > 1 && letters.iter().all(|c| c.is_uppercase()) {
        return None; // ALL CAPS says nothing about case
    }
    if ALONE.contains(&w.to_lowercase().as_str()) {
        return (!line_start).then(|| w.starts_with(char::is_uppercase));
    }
    let bare: String = w.chars().filter(|c| *c != '-').collect();
    for s in SUFFIXES {
        if bare.len() > s.len() + 1 {
            if bare.ends_with(s) {
                return Some(true);
            }
            if bare.ends_with(&s.to_lowercase()) {
                return Some(false);
            }
        }
    }
    None
}

/// Two different keys that differ in who is meant: kasihku/kasihMu, Kau/Dia, kasih/kasihNya.
pub fn pronoun_swap(a: &str, b: &str) -> bool {
    const P: &[&str] = &["ku", "kau", "mu", "dia", "ia", "nya", "kami", "kita"];
    if a == b {
        return false;
    }
    if P.contains(&a) && P.contains(&b) {
        return true;
    }
    let split = |w: &str| -> (String, &'static str) {
        for s in ["nya", "mu", "ku"] {
            if w.len() > s.len() + 2 && w.ends_with(s) {
                return (w[..w.len() - s.len()].to_owned(), s);
            }
        }
        (w.to_owned(), "")
    };
    let prefix = |w: &str| -> (String, &'static str) {
        for p in ["kau", "ku"] {
            if w.len() > p.len() + 2 && w.starts_with(p) {
                return (w[p.len()..].to_owned(), p);
            }
        }
        (w.to_owned(), "")
    };
    let ((sa, xa), (sb, xb)) = (split(a), split(b));
    if sa == sb && xa != xb {
        return true;
    }
    let ((pa, ya), (pb, yb)) = (prefix(a), prefix(b));
    pa == pb && ya != yb
}

/// HTML page to text lines: tags dropped, block ends become line breaks, entities decoded.
pub fn html_to_text(html: &str) -> String {
    let mut out = String::with_capacity(html.len() / 3);
    let lower = html.to_ascii_lowercase();
    let mut i = 0;
    let b = html.as_bytes();
    while i < b.len() {
        if b[i] == b'<' {
            let rest = &lower[i..];
            let skip_to = |end: &str| rest.find(end).map_or(b.len(), |p| i + p + end.len());
            if rest.starts_with("<script") {
                i = skip_to("</script>");
                continue;
            }
            if rest.starts_with("<style") {
                i = skip_to("</style>");
                continue;
            }
            if rest.starts_with("<!--") {
                i = skip_to("-->");
                continue;
            }
            let end = rest.find('>').map_or(b.len(), |p| i + p + 1);
            let tag = &lower[i + 1..end.saturating_sub(1).max(i + 1)];
            let name: String = tag
                .trim_start_matches('/')
                .chars()
                .take_while(|c| c.is_alphanumeric())
                .collect();
            if [
                "br", "p", "div", "li", "h1", "h2", "h3", "h4", "tr", "pre", "section", "article",
            ]
            .contains(&name.as_str())
            {
                out.push('\n');
            }
            i = end;
        } else {
            let next = html[i..].find('<').map_or(b.len(), |p| i + p);
            out.push_str(&decode_entities(&html[i..next]));
            i = next;
        }
    }
    out
}

fn decode_entities(s: &str) -> String {
    if !s.contains('&') {
        return s.to_owned();
    }
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    while let Some(p) = rest.find('&') {
        out.push_str(&rest[..p]);
        rest = &rest[p..];
        let Some(semi) = rest.bytes().take(12).position(|b| b == b';') else {
            out.push('&');
            rest = &rest[1..];
            continue;
        };
        let ent = &rest[1..semi];
        let ch = match ent {
            "amp" => Some('&'),
            "lt" => Some('<'),
            "gt" => Some('>'),
            "quot" => Some('"'),
            "apos" | "rsquo" | "lsquo" => Some('\''),
            "nbsp" => Some(' '),
            "hellip" => Some('…'),
            _ if ent.starts_with("#x") => u32::from_str_radix(&ent[2..], 16)
                .ok()
                .and_then(char::from_u32),
            _ if ent.starts_with('#') => ent[1..].parse().ok().and_then(char::from_u32),
            _ => None,
        };
        match ch {
            Some(c) => {
                out.push(c);
                rest = &rest[semi + 1..];
            }
            None => {
                out.push('&');
                rest = &rest[1..];
            }
        }
    }
    out.push_str(rest);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn elisions_and_pronouns() {
        assert_eq!(key("s'mua"), key("semua"));
        assert_eq!(key("T'rima"), key("terima"));
        assert_eq!(key("kar'na"), key("karena"));
        assert_eq!(key("'Kau"), key("Engkau"));
        assert_eq!(key("anug'rah"), key("anugerah"));
        assert_ne!(key("serial"), key("setiap"));
        assert_eq!(divine("kasih-Mu", false), Some(true));
        assert_eq!(divine("kasihMu", true), Some(true));
        assert_eq!(divine("kasihmu", false), Some(false));
        assert_eq!(divine("KASIHMU", false), None);
        assert_eq!(divine("Dia", true), None);
        assert!(pronoun_swap(&key("kasihku"), &key("kasihMu")));
        assert!(pronoun_swap(&key("Kau"), &key("Dia")));
        assert!(!pronoun_swap(&key("setiap"), &key("serial")));
    }

    #[test]
    fn markers_and_translation() {
        let (l, t) = lines(
            "Reff:\nHaleluya (2x)\n(Haleluya)\n1. Suci, suci\nKembali ke Reff",
            true,
        );
        assert_eq!(
            l,
            vec![
                vec!["Haleluya".to_owned()],
                vec!["Suci".to_owned(), "suci".to_owned()]
            ]
        );
        assert_eq!(t.len(), 1);
        assert_eq!(html_to_text("a<br>b&amp;c<script>x</script>d"), "a\nb&cd");
        assert_eq!(decode_entities("x &rsquo; ’’’’"), "x ' ’’’’");
        assert!(is_chord("C/E") && is_chord("Am7") && is_chord("F#m") && is_chord("|"));
        assert!(!is_chord("Di") && !is_chord("Dia") && !is_chord("Bapa"));
    }
}
