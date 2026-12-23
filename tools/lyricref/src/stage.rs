//! The lyric-reference stage for one presentation, at prep time: find references, compare, and turn
//! what the references settle into engine::model::LyricReference, which engine::spelling::net applies
//! before the house rules. Every settled difference becomes a place: this box, these words, this
//! occurrence, so a change in one line or across several words is kept exactly. What the references
//! leave open goes to the adjudicator; its accepts come back here as places too.

use crate::compare::{Song, hymnal, run_sources};
use crate::sources::Net;
use crate::text;
use engine::model::{Element, LyricReference, Presentation, ReferencePlace};
use engine::spelling::net::kind_of;
use engine::spelling::{Context, House, Kind, norm_apostrophe, words};
use serde_json::Value;

/// The adjudicator's model (owner 2026-12-22: Opus 5.6, measured that day: 70 of 72 right, all 63 at confidence 0.8 or more).
pub const MODEL: &str = "claude-opus-5-6";
/// Accepts below this stay held for the pre-service check (measured: 80 of 80 right at 0.8).
pub const MIN_CONFIDENCE: f32 = 0.8;

pub struct Stage {
    /// Everything found and compared (the CLI's JSON; "evidence" holds auto, kept, questions).
    pub found: Value,
    /// None when no reference holds the song.
    pub reference: Option<LyricReference>,
}

/// The lyric boxes of a presentation in group order: (group, slide id, element, text); announcements
/// and scripture boxes inside a song are no lyrics and are not compared.
pub fn boxes(p: &Presentation) -> Vec<(String, String, u32, String)> {
    let mut out = Vec::new();
    for g in &p.groups {
        for s in g.slides.iter().filter(|s| s.enabled) {
            for (i, e) in s.elements.iter().enumerate() {
                if let Element::Text(b) = e
                    && !b.text.trim().is_empty()
                    && kind_of(p, &b.text, &[]) == Kind::Lyric
                {
                    out.push((g.name.clone(), s.id.clone(), i as u32, b.text.clone()));
                }
            }
        }
    }
    out
}

/// The lyric boxes as (group, text), for the comparison.
pub fn groups(p: &Presentation) -> Vec<(String, String)> {
    let mut out: Vec<(String, String)> = Vec::new();
    let mut last = String::new();
    for (g, _, _, t) in boxes(p) {
        // consecutive boxes of one group form it; the same name later is another group
        if out.is_empty() || g != last {
            out.push((g.clone(), String::new()));
            last = g;
        }
        let cur = &mut out.last_mut().expect("pushed above").1;
        cur.push_str(&t);
        cur.push('\n');
    }
    out
}

/// Searches and compares. Network; run it on a background thread.
pub fn look_up(p: &Presentation, net: &mut Net, search: &str) -> Value {
    let song = Song::from_groups(&p.name, groups(p));
    run_sources(
        &song,
        net,
        &["lrclib", "kidung", "alkitab", "web"],
        search,
        6,
    )
}

/// A single unopposed reading can raise a pronoun question for the operator.
/// Keep this out of unattended preparation. The spelling pass alone would
/// otherwise suggest fixing punctuation while retaining the wrong person.
pub fn pronoun_question(q: &Value) -> bool {
    if q["kind"] != "pronoun" || !q["keep_ours"].as_array().is_some_and(Vec::is_empty) {
        return false;
    }
    let Some([reading]) = q["readings"].as_array().map(Vec::as_slice) else { return false };
    let ours = q["ours"].as_str().unwrap_or("");
    let other = reading["text"].as_str().unwrap_or("");
    let context = ["before", "after"].iter()
        .map(|k| q[*k].as_str().unwrap_or("").split_whitespace().count()).sum::<usize>();
    context >= 3 && !other.is_empty() && !ours.contains(' ') && !other.contains(' ')
        && text::pronoun_swap(&text::key(ours), &text::key(other))
}

/// The verdict from what `look_up` found. `accepted`: ids of the open questions the adjudicator
/// accepted. No network.
pub fn verdict(
    p: &Presentation,
    house: &House,
    found: &Value,
    accepted: &[String],
) -> Option<LyricReference> {
    let ev = &found["evidence"];
    let refs = ev["references"].as_array().cloned().unwrap_or_default();
    if refs.is_empty() {
        return None;
    }
    let source = best_source(found);
    let bx = boxes(p);
    let mut places: Vec<ReferencePlace> = Vec::new();
    let settled = ev["auto"].as_array().into_iter().flatten().chain(
        ev["questions"]
            .as_array()
            .into_iter()
            .flatten()
            .filter(|q| {
                q["id"]
                    .as_str()
                    .is_some_and(|id| accepted.iter().any(|a| a == id))
            }),
    );
    for q in settled {
        let reading = q["readings"]
            .as_array()
            .and_then(|r| {
                r.iter()
                    .max_by_key(|x| x["references"].as_array().map_or(0, Vec::len))
            })
            .and_then(|r| r["text"].as_str())
            .unwrap_or("");
        let ours = q["ours"].as_str().unwrap_or("");
        let (before, after) = (
            q["before"].as_str().unwrap_or(""),
            q["after"].as_str().unwrap_or(""),
        );
        for pl in locate(&bx, ours, reading, before, after) {
            if !places.contains(&pl) {
                places.push(pl);
            }
        }
    }
    // the case of a word for God and of a capitalised word mid-line, as a hymnal writes it (or two
    // references agree, and none writes it our way): "Ketiga-nya yang esa" to "Ketiga-Nya yang Esa"
    for pl in case_places(&bx, &refs) {
        if !places.iter().any(|x| {
            x.slide_id == pl.slide_id && x.element == pl.element && overlaps(&x.before, &pl.before)
        }) {
            places.push(pl);
        }
    }
    // words a house rule would change but the reference writes as we do ("sorga" in a KJ hymn,
    // "Ketiga-Nya" in KPPK)
    let ref_words: Vec<String> = refs
        .iter()
        .filter_map(|r| r["text"].as_str())
        .flat_map(|t| {
            words(t)
                .map(|(_, w)| norm_apostrophe(w))
                .collect::<Vec<_>>()
        })
        .collect();
    let mut keep: Vec<String> = Vec::new();
    for (_, _, _, t) in &bx {
        for c in house
            .findings(t, Kind::Lyric, &Context::default())
            .into_iter()
            .filter(|c| !engine::spelling::net::house_style(&c.rule))
        {
            let w = norm_apostrophe(&c.before);
            // whole words of four letters or more: "di" or "ke" in keep would stop every di/ke rule
            if !w.contains(' ')
                && w.chars().filter(|c| c.is_alphabetic()).count() >= 4
                && ref_words.contains(&w)
                && !keep.contains(&c.before)
            {
                keep.push(c.before.clone());
            }
        }
    }
    Some(LyricReference {
        source,
        keep,
        prefer: Vec::new(),
        places,
    })
}

pub enum Outcome {
    /// Nothing could be looked up: no network (or every source refused).
    Offline,
    /// Looked up; nothing to change.
    Unchanged,
    /// The song with its reference verdict, the net's corrections and the adjudicator's decisions
    /// recorded in it, and the corrections made (for the event and Undo).
    Prepared(Presentation, Vec<engine::model::Correction>),
}

/// One song through the stage, as core::prep runs it: references, the adjudicator on what they leave
/// open, the verdict and the net's corrections, then the adjudicator on the house rules' held items.
/// Network and the Claude API; slow, so never on the frame thread.
pub fn prepare(
    doc: &Presentation,
    spelling: &engine::spelling::net::Net,
    net: &mut Net,
    search: &str,
    model: &str,
    min_confidence: f32,
) -> Outcome {
    // a web reference exists for published lyrics only; other text gets the model on the house rules
    if !matches!(doc.library.as_str(), "Song" | "SING") {
        let mut out = doc.clone();
        let judge = crate::adjudicate::Claude {
            model: model.into(),
            effort: "medium".into(),
            references: Vec::new(),
            notes: Default::default(),
            last: Default::default(),
        };
        let made =
            engine::spelling::net::adjudicate(spelling, &mut out, &[], &judge, min_confidence);
        if made.is_empty() && out.spelling.rejected.len() == doc.spelling.rejected.len() {
            return Outcome::Unchanged;
        }
        return Outcome::Prepared(out, made);
    }
    let found = look_up(doc, net, search);
    let searched = |s: &str| found["sources"][s]["candidates"].as_u64().unwrap_or(0) > 0;
    let pages = found["sources"]["web"]["fetched"]
        .as_array()
        .map_or(0, Vec::len);
    if !searched("lrclib")
        && !searched("kidung")
        && !searched("alkitab")
        && pages == 0
        && net.fetch("https://lrclib.net/").is_none()
    {
        return Outcome::Offline;
    }
    let evidence = &found["evidence"];
    // the references' open questions, decided by the model (its answers are cached by their request)
    let mut accepted: Vec<String> = Vec::new();
    if evidence["questions"]
        .as_array()
        .is_some_and(|q| !q.is_empty())
    {
        let packet = crate::adjudicate::reference_packet(evidence);
        let key = format!("adjudicate:{model}:{packet}");
        let answer = net.cached(&key, || {
            crate::adjudicate::ask(&packet, model, "medium")
                .ok()
                .map(|a| a["verdicts"].to_string())
        });
        for v in answer
            .and_then(|a| serde_json::from_str::<Value>(&a).ok())
            .as_ref()
            .and_then(|v| v.as_array())
            .into_iter()
            .flatten()
        {
            if v["decision"] == "accept"
                && v["confidence"].as_f64().unwrap_or(0.0) >= min_confidence as f64
            {
                accepted.extend(v["id"].as_str().map(str::to_owned));
            }
        }
    }
    let mut out = doc.clone();
    if let Some(v) = verdict(doc, &spelling.house, &found, &accepted) {
        out.reference = Some(v);
    }
    let mut made = engine::spelling::net::correct_presentation(spelling, &mut out, &[]);
    let judge = crate::adjudicate::Claude {
        model: model.into(),
        effort: "medium".into(),
        references: evidence["references"]
            .as_array()
            .cloned()
            .unwrap_or_default(),
        notes: Default::default(),
        last: Default::default(),
    };
    made.extend(engine::spelling::net::adjudicate(
        spelling,
        &mut out,
        &[],
        &judge,
        min_confidence,
    ));
    if made.is_empty()
        && out.reference == doc.reference
        && out.spelling.rejected.len() == doc.spelling.rejected.len()
    {
        return Outcome::Unchanged;
    }
    Outcome::Prepared(out, made)
}

/// Runs the whole stage for the CLI: look up, then the verdict.
pub fn run(
    p: &Presentation,
    house: &House,
    net: &mut Net,
    search: &str,
    accepted: &[String],
) -> Stage {
    let found = look_up(p, net, search);
    let reference = verdict(p, house, &found, accepted);
    Stage { found, reference }
}

/// The source named in the verdict: a hymnal when one holds the song, else the closest reference.
fn best_source(found: &Value) -> String {
    for s in ["alkitab", "kidung"] {
        if let Some(url) = found["sources"][s]["best"]["url"].as_str() {
            return url.to_owned();
        }
    }
    ["lrclib"]
        .iter()
        .filter_map(|s| {
            found["sources"][*s]["best"].as_object().map(|b| {
                (
                    b["similarity"].as_f64().unwrap_or(0.0),
                    b["url"].as_str().unwrap_or("").to_owned(),
                )
            })
        })
        .chain(
            found["sources"]["web"]["pages"]
                .as_array()
                .into_iter()
                .flatten()
                .map(|b| {
                    (
                        b["similarity"].as_f64().unwrap_or(0.0),
                        b["url"].as_str().unwrap_or("").to_owned(),
                    )
                }),
        )
        .max_by(|a, b| a.0.total_cmp(&b.0))
        .map(|b| b.1)
        .unwrap_or_default()
}

fn overlaps(a: &str, b: &str) -> bool {
    a.contains(b) || b.contains(a)
}

fn norm(w: &str) -> String {
    w.chars()
        .map(|c| match c {
            '\u{2019}' | '\u{2018}' | '\u{2032}' | '`' | '\u{b4}' => '\'',
            c => c,
        })
        .collect()
}

/// The words of a box as typed, with their byte offsets (the splitting of text::lines).
fn raw_words(t: &str) -> Vec<(usize, &str)> {
    let mut out = Vec::new();
    let is_word = |c: char| c.is_alphanumeric() || "'-\u{2019}\u{2018}\u{2032}`\u{b4}".contains(c);
    let mut start = None;
    for (i, c) in t.char_indices().chain([(t.len(), ' ')]) {
        match (start, is_word(c) && i < t.len()) {
            (None, true) => start = Some(i),
            (Some(s), false) => {
                let w = &t[s..i];
                let trimmed =
                    w.trim_start_matches(|c: char| c == '-' || "'\u{2019}\u{2018}".contains(c));
                let lead = w.len() - trimmed.len();
                let trimmed =
                    trimmed.trim_end_matches(|c: char| c == '-' || "'\u{2019}\u{2018}".contains(c));
                if !trimmed.is_empty() {
                    out.push((s + lead, trimmed));
                }
                start = None;
            }
            _ => {}
        }
    }
    out
}

/// Where `needle` stands as whole words in `text`, in order (as engine::spelling::net counts them).
fn word_matches(text: &str, needle: &str) -> Vec<usize> {
    let boundary = |c: Option<char>| {
        c.is_none_or(|c| !(c.is_alphanumeric() || c == '\'' || c == '\u{2019}' || c == '-'))
    };
    let mut out = Vec::new();
    let mut from = 0;
    while let Some(i) = text[from..].find(needle).map(|i| i + from) {
        if boundary(text[..i].chars().next_back())
            && boundary(text[i + needle.len()..].chars().next())
        {
            out.push(i);
        }
        from = i + needle.len().max(1);
    }
    out
}

/// The places in the song's boxes where `ours` stands between `before` and `after` (the hunk's
/// context), each as a place that writes `reading` there. A deletion or insertion takes the word
/// before it along, so the place has words to find.
fn locate(
    bx: &[(String, String, u32, String)],
    ours: &str,
    reading: &str,
    before: &str,
    after: &str,
) -> Vec<ReferencePlace> {
    let ow: Vec<String> = ours.split_whitespace().map(norm).collect();
    let bw: Vec<String> = before.split_whitespace().map(norm).collect();
    let aw: Vec<String> = after.split_whitespace().map(norm).collect();
    let mut out = Vec::new();
    for (_, slide, element, t) in bx {
        let rw = raw_words(t);
        let typed: Vec<String> = rw.iter().map(|(_, w)| norm(w)).collect();
        let n = ow.len();
        if typed.len() < n.max(1) {
            continue;
        }
        for i in 0..=typed.len() - n.max(1) {
            if n > 0 && typed[i..i + n] != ow[..] {
                continue;
            }
            // the context words that fall inside this box must agree
            let pre = &typed[i.saturating_sub(bw.len())..i];
            let post = &typed[(i + n).min(typed.len())..(i + n + aw.len()).min(typed.len())];
            if !bw.ends_with(pre) || !aw.starts_with(post) {
                continue;
            }
            if n == 0 && (pre.len() + post.len()) == 0 {
                continue; // an insertion needs a neighbour in the box
            }
            // span in the box: our words, or the word before (after) them for a pure insertion
            let (from, to, lead) = if n > 0 {
                (rw[i].0, rw[i + n - 1].0 + rw[i + n - 1].1.len(), None)
            } else if i > 0 {
                (rw[i - 1].0, rw[i - 1].0 + rw[i - 1].1.len(), Some(true))
            } else {
                (rw[i].0, rw[i].0 + rw[i].1.len(), Some(false))
            };
            let mut before_text = t[from..to].to_owned();
            let mut after_text = match lead {
                None => reading.to_owned(),
                Some(true) => format!("{before_text} {reading}"),
                Some(false) => format!("{reading} {before_text}"),
            };
            if n > 0 && reading.is_empty() {
                // a deletion: take the word before along, so "X ours" becomes "X"
                if i == 0 {
                    continue;
                }
                let start = rw[i - 1].0;
                before_text = t[start..to].to_owned();
                after_text = rw[i - 1].1.to_owned();
            }
            let at = if n > 0 && !reading.is_empty() {
                from
            } else {
                t[..to].rfind(&before_text).unwrap_or(from)
            };
            let occurrence = word_matches(t, &before_text)
                .iter()
                .position(|&m| m == at)
                .unwrap_or(0) as u32;
            out.push(ReferencePlace {
                slide_id: slide.clone(),
                element: *element,
                before: before_text,
                after: case_from(&t[from..to], &after_text),
                occurrence,
            });
        }
    }
    out
}

/// Our elisions and letters where the reference differs only in case: "anug'rah-mu" with the
/// reference's "anugrahMu" becomes "anug'rah-Mu".
fn case_from(ours: &str, reading: &str) -> String {
    let k = |s: &str| text::key(&norm(s));
    let (ow, rw): (Vec<&str>, Vec<&str>) = (
        ours.split_whitespace().collect(),
        reading.split_whitespace().collect(),
    );
    if ow.len() != rw.len() || ow.iter().zip(&rw).any(|(a, b)| k(a) != k(b)) {
        return reading.to_owned();
    }
    ow.iter()
        .zip(&rw)
        .map(|(o, r)| {
            let first = |w: &str| -> String {
                // a capital the reference has at the start of the word ("Roh-Mu" for the Spirit)
                let mut c = w.chars();
                match (c.next(), r.chars().next()) {
                    (Some(f), Some(rf)) if rf.is_uppercase() && f.is_lowercase() => {
                        rf.to_string() + c.as_str()
                    }
                    _ => w.to_owned(),
                }
            };
            for s in ["nya", "mu", "ku"] {
                if o.to_lowercase().ends_with(s)
                    && r.to_lowercase().ends_with(s)
                    && o.len() > s.len()
                {
                    let cut = o.len() - s.len();
                    return first(&format!("{}{}", &o[..cut], &r[r.len() - s.len()..]));
                }
            }
            first(o)
        })
        .collect::<Vec<_>>()
        .join(" ")
}

/// Words we write in lowercase mid-line where a hymnal (or two references, with none writing it our
/// way) capitalises them: God's -Nya/-Mu ("Ketiga-nya"), and names ("esa" in "yang Esa").
fn case_places(bx: &[(String, String, u32, String)], refs: &[Value]) -> Vec<ReferencePlace> {
    // key -> (capitalised form, hymnal capital, other capital, hymnal lowercase, other lowercase)
    let mut forms: std::collections::HashMap<String, (String, usize, usize, usize, usize)> =
        Default::default();
    for r in refs {
        let is_hymnal = hymnal(
            r["source"].as_str().unwrap_or(""),
            r["label"].as_str().unwrap_or(""),
        );
        let mut seen = std::collections::HashSet::new();
        for line in r["text"].as_str().unwrap_or("").lines() {
            for (i, (_, w)) in raw_words(line).into_iter().enumerate() {
                let key = text::key(&norm(w));
                if !seen.insert((key.clone(), w.to_owned())) {
                    continue;
                }
                let capital = upper_part(w, i == 0);
                let e = forms.entry(key).or_insert((String::new(), 0, 0, 0, 0));
                match (capital, is_hymnal) {
                    (Some(true), true) => {
                        e.0 = w.to_owned();
                        e.1 += 1
                    }
                    (Some(true), false) => {
                        if e.0.is_empty() {
                            e.0 = w.to_owned();
                        }
                        e.2 += 1
                    }
                    (Some(false), true) => e.3 += 1,
                    (Some(false), false) => e.4 += 1,
                    (None, _) => {}
                }
            }
        }
    }
    let mut out = Vec::new();
    for (_, slide, element, t) in bx {
        for line_start in std::iter::once(0).chain(t.match_indices('\n').map(|(i, _)| i + 1)) {
            let line_end = t[line_start..]
                .find('\n')
                .map_or(t.len(), |i| line_start + i);
            for (i, (off, w)) in raw_words(&t[line_start..line_end]).into_iter().enumerate() {
                let Some((form, hy, other, hy_low, other_low)) = forms.get(&text::key(&norm(w)))
                else {
                    continue;
                };
                // a Shift slip inside a word the reference writes ("KeTiga-Nya" for "Ketiga-Nya")
                if slip(w, form) && *hy > 0 {
                    let at = line_start + off;
                    let occurrence = word_matches(t, w)
                        .iter()
                        .position(|&m| m == at)
                        .unwrap_or(0) as u32;
                    out.push(ReferencePlace {
                        slide_id: slide.clone(),
                        element: *element,
                        before: w.to_owned(),
                        after: copy_case(w, form),
                        occurrence,
                    });
                    continue;
                }
                if upper_part(w, i == 0) != Some(false) {
                    continue;
                }
                // a hymnal decides; without one, two references and none the other way
                let decided = if *hy > 0 {
                    *hy_low == 0
                } else {
                    *other >= 2 && *other_low == 0 && *hy_low == 0
                };
                if form.is_empty() || !decided {
                    continue;
                }
                let after = case_from(w, form);
                if after == w {
                    continue;
                }
                let at = line_start + off;
                let occurrence = word_matches(t, w)
                    .iter()
                    .position(|&m| m == at)
                    .unwrap_or(0) as u32;
                out.push(ReferencePlace {
                    slide_id: slide.clone(),
                    element: *element,
                    before: w.to_owned(),
                    after,
                    occurrence,
                });
            }
        }
    }
    out
}

/// Same letters as the reference's form, but a capital inside the word where the form has none (and
/// the word is no ALL CAPS): a Shift slip.
fn slip(w: &str, form: &str) -> bool {
    let (a, b) = (norm(w), norm(form));
    let letters = |s: &str| {
        s.chars()
            .filter(|c| c.is_alphabetic())
            .collect::<Vec<char>>()
    };
    let (la, lb) = (letters(&a), letters(&b));
    la.len() == lb.len()
        && la.len() > 2
        && !la.iter().all(|c| c.is_uppercase())
        && la
            .iter()
            .zip(&lb)
            .all(|(x, y)| x.to_lowercase().eq(y.to_lowercase()))
        && la
            .iter()
            .zip(&lb)
            .skip(1)
            .any(|(x, y)| x.is_uppercase() && y.is_lowercase())
}

/// `w` with the letter case of `form` (same letters), keeping our apostrophes and hyphens.
fn copy_case(w: &str, form: &str) -> String {
    let mut cases = form
        .chars()
        .filter(|c| c.is_alphabetic())
        .map(|c| c.is_uppercase());
    w.chars()
        .map(|c| {
            if c.is_alphabetic() {
                if cases.next().unwrap_or(false) {
                    c.to_uppercase().next().unwrap_or(c)
                } else {
                    c.to_lowercase().next().unwrap_or(c)
                }
            } else {
                c
            }
        })
        .collect()
}

/// Whether the part of a word that can carry a capital for God or a name has it: the pronoun suffix
/// (-Nya, -Mu, -Ku), else the first letter mid-line. None: nothing to say (start of a line, ALL CAPS).
fn upper_part(w: &str, line_start: bool) -> Option<bool> {
    let letters: Vec<char> = w.chars().filter(|c| c.is_alphabetic()).collect();
    if letters.len() < 2 || letters.iter().all(|c| c.is_uppercase()) {
        return None;
    }
    let bare: String = w.chars().filter(|c| *c != '-').collect();
    for s in ["Nya", "Mu", "Ku"] {
        if bare.len() > s.len() + 1 && w.contains('-') {
            if bare.ends_with(s) {
                return Some(true);
            }
            if bare.ends_with(&s.to_lowercase()) {
                return Some(false);
            }
        }
    }
    if line_start {
        return None;
    }
    // shortcut: only names the hymnals capitalise mid-line and we write in lowercase ("Esa", "Roh",
    // "Kudus"); a word list grows here if other names come up
    const NAMES: &[&str] = &[
        "esa", "roh", "kudus", "putra", "bapa", "tuhan", "allah", "yesus", "kristus", "anak",
    ];
    if !NAMES.contains(&w.to_lowercase().as_str()) {
        return None;
    }
    Some(w.starts_with(char::is_uppercase))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn bx(t: &str) -> Vec<(String, String, u32, String)> {
        vec![("V".into(), "s1".into(), 0, t.into())]
    }

    #[test]
    fn places_are_exact() {
        // one "hari" of two
        let p = locate(
            &bx("Di hari yang beku\nHari yang baru"),
            "hari",
            "hati",
            "KehangatanMu kirimkan Di",
            "yang beku Hari",
        );
        assert_eq!(
            p,
            vec![ReferencePlace {
                slide_id: "s1".into(),
                element: 0,
                before: "hari".into(),
                after: "hati".into(),
                occurrence: 0
            }]
        );
        // our elision stays, the case follows the reference
        let p = locate(
            &bx("dalam anug’rah-mu"),
            "anug'rah-mu",
            "anugrahMu",
            "dalam",
            "dalam naungan-mu",
        );
        assert_eq!(p[0].before, "anug’rah-mu");
        assert_eq!(p[0].after, "anug’rah-Mu");
        // a phrase
        let p = locate(
            &bx("Hormat bagi Raja surga"),
            "Raja surga",
            "Kristus",
            "Hormat bagi",
            "Tuhan Atas",
        );
        assert_eq!(
            (p[0].before.as_str(), p[0].after.as_str()),
            ("Raja surga", "Kristus")
        );
    }

    #[test]
    fn ketiga_takes_the_hymnal_case() {
        let refs = vec![
            serde_json::json!({"source": "alkitab", "label": "KPPK 391", "text": "Hormat bagi Roh Penghibur, Ketiga-Nya yang Esa.\nHaleluya! Haleluya! Ketiga-Nya yang Esa."}),
        ];
        let p = case_places(
            &bx("KeTiga-Nya yang Esa\nHaleluya Haleluya\nKetiga-nya yang esa"),
            &refs,
        );
        let got: Vec<(&str, &str)> = p
            .iter()
            .map(|x| (x.before.as_str(), x.after.as_str()))
            .collect();
        assert_eq!(
            got,
            vec![
                ("KeTiga-Nya", "Ketiga-Nya"),
                ("Ketiga-nya", "Ketiga-Nya"),
                ("esa", "Esa")
            ]
        );
        // a lyric blog alone is not enough
        let blog = vec![
            serde_json::json!({"source": "web", "label": "lirik.example", "text": "Ketiga-Nya yang Esa"}),
        ];
        assert!(case_places(&bx("Ketiga-nya yang esa"), &blog).is_empty());
    }
}
