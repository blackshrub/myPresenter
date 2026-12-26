//! The net: engine::spelling applied to presentations, the one place every text input passes before it
//! is stored (edits over the API, live typing included; ProPresenter imports; paste and PPTX later).
//! Automatic corrections are recorded in the presentation's SpellingLog with their rule; an undo puts the
//! text back and is remembered for that text box. Scripture is never corrected word by word: it is
//! compared with the Bible, and a difference becomes a suggestion with the Bible's wording.

use super::{scripture_check, Change, Context, House, Kind, Lang, LineIndex, Scripture};
use crate::bible::{parse_reference, Bible, Passage};
use crate::model::{Correction, Element, Library, LyricReference, Presentation, Rejection, SpellingLog};

/// The house rules plus the library's own words and lines, built once when the core starts.
pub struct Net {
    pub house: House,
    pub index: LineIndex,
}

impl Net {
    /// `house` learns the library's words (names, lyric words the dictionaries lack); the line index
    /// holds the library's lines for real-word suggestions ("serial" where other slides say "setiap").
    pub fn new(mut house: House, lib: &Library) -> Net {
        let texts: Vec<&str> = boxes(lib).collect();
        house.learn(texts.iter().copied());
        let mut index = LineIndex::default();
        for t in texts {
            index.add(t);
        }
        Net { house, index }
    }
}

/// Every text box, and the text kept with picture slides (imported PowerPoint and PDF decks).
fn boxes(lib: &Library) -> impl Iterator<Item = &str> {
    lib.presentations.iter().flat_map(|p| p.groups.iter()).flat_map(|g| g.slides.iter()).flat_map(|s| {
        let texts = s.elements.iter().filter_map(|e| match e {
            Element::Text(t) => Some(t.text.as_str()),
            _ => None,
        });
        texts.chain(s.source_text.iter().flat_map(|t| t.paragraphs.iter().map(String::as_str)))
    })
}

/// A line that is only a Bible reference: "Roma 5:8", "Mazmur 90:1-12", "Matius 6:13a", "yesaya 9:1-6 tb".
pub fn reference_line(l: &str) -> Option<Vec<Passage>> {
    let l = l.trim();
    if l.is_empty() || l.len() > 40 || !l.contains(':') || !l.starts_with(|c: char| c.is_alphanumeric()) {
        return None;
    }
    // a translation tag ("tb", "(TJB)") and a verse part ("13a") are not part of the reference
    let cut = l.trim_end_matches(|c: char| c.is_alphabetic() && c.is_lowercase() || c == ' ');
    let cut = cut.trim_end_matches(|c: char| c.is_ascii_uppercase() || c == ' ' || c == '(' || c == ')');
    parse_reference(if cut.is_empty() { l } else { cut }).ok().filter(|p| !p.is_empty())
}

/// The passages a box is about: its own reference line, else the presentation's reference, else its
/// name ("Roma 5_8-9 (TJB)").
pub fn passages(p: &Presentation, text: &str) -> Vec<Passage> {
    if let Some(ps) = text.lines().find_map(reference_line) {
        return ps;
    }
    if let Some(ps) = p.bible_reference.as_deref().and_then(reference_line) {
        return ps;
    }
    let from_name = p.name.split(" (").next().unwrap_or("").replace('_', ":");
    if from_name.contains(':') { parse_reference(&from_name).unwrap_or_default() } else { Vec::new() }
}

/// Whether a comparison of this presentation reads the Bibles: a box carries a reference line, or it
/// is a scripture presentation.
pub fn needs_bibles(p: &Presentation) -> bool {
    scriptural(p) || p.groups.iter().flat_map(|g| &g.slides).flat_map(|s| &s.elements).any(|e|
        matches!(e, Element::Text(t) if t.text.lines().any(|l| reference_line(l).is_some())))
}

fn scriptural(p: &Presentation) -> bool {
    !matches!(p.library.as_str(), "Song" | "SING") && (p.bible_reference.is_some() || p.name.contains("(TJB)"))
}

/// What a text box holds. A box with a reference line, or one that reads like a verse of a scripture
/// presentation, is scripture; songs are lyrics; the rest (announcements, liturgy) is other text.
/// Without Bibles (still loading) a box in a scripture presentation counts as scripture: left alone.
pub fn kind_of(p: &Presentation, text: &str, bibles: &[&Bible]) -> Kind {
    if text.lines().any(|l| reference_line(l).is_some()) {
        return Kind::Scripture;
    }
    let lyric = matches!(p.library.as_str(), "Song" | "SING");
    if scriptural(p) {
        if bibles.is_empty() {
            return Kind::Scripture;
        }
        let ps = passages(p, text);
        if !ps.is_empty() && !matches!(scripture_check(text, bibles, &ps), Scripture::Unknown) {
            return Kind::Scripture;
        }
        return Kind::Other; // an announcement inside "Kejadian 1_1 (TJB)"
    }
    if lyric || p.library == "Ayat" { Kind::Lyric } else { Kind::Other }
}

/// Bytes at the end of `text` that are still being typed and stay as they are: trailing spaces (the
/// word before them is finished), or the last word when the text ends inside it.
pub fn unfinished_tail(text: &str) -> usize {
    let trimmed = text.trim_end_matches([' ', '\t']);
    if trimmed.len() < text.len() {
        return text.len() - trimmed.len();
    }
    let in_word = |c: char| c.is_alphanumeric() || matches!(c, '\'' | '’' | '‘' | '-');
    let start = text.char_indices().rev().take_while(|(_, c)| in_word(*c)).last().map_or(text.len(), |(i, _)| i);
    text.len() - start
}

fn box_text<'a>(p: &'a Presentation, slide_id: &str, element: u32) -> Option<&'a str> {
    let s = p.groups.iter().flat_map(|g| g.slides.iter()).find(|s| s.id == slide_id)?;
    match s.elements.get(element as usize)? {
        Element::Text(t) => Some(&t.text),
        _ => None,
    }
}

fn box_text_mut<'a>(p: &'a mut Presentation, slide_id: &str, element: u32) -> Option<&'a mut String> {
    let s = p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).find(|s| s.id == slide_id)?;
    match s.elements.get_mut(element as usize)? {
        Element::Text(t) => Some(&mut t.text),
        _ => None,
    }
}

fn rejected_in(log: &SpellingLog, slide_id: &str, element: u32) -> Vec<(String, String)> {
    log.rejected.iter().filter(|r| r.slide_id == slide_id && r.element == element).map(|r| (r.rule.clone(), r.before.clone())).collect()
}

fn record(log: &mut SpellingLog, mut c: Correction) -> Correction {
    log.next_id += 1;
    c.id = log.next_id;
    log.corrections.push(c.clone());
    if log.corrections.len() > SpellingLog::KEEP {
        let extra = log.corrections.len() - SpellingLog::KEEP;
        log.corrections.drain(..extra);
    }
    c
}

/// The language of the texts of `p` together: one misspelled line cannot tell, the song can.
fn song(net: &Net, p: &Presentation) -> Option<Lang> {
    let texts = p.groups.iter().flat_map(|g| &g.slides).flat_map(|s| &s.elements).filter_map(|e| match e {
        Element::Text(t) => Some(t.text.as_str()),
        _ => None,
    });
    Some(net.house.song(texts))
}

/// Runs the automatic rules on one text box and records what they changed. `live`: the box is being
/// typed in, so its unfinished tail stays as typed. Scripture boxes are never changed here.
pub fn correct_box(net: &Net, p: &mut Presentation, slide_id: &str, element: u32, live: bool, bibles: &[&Bible]) -> Vec<Correction> {
    if speakers_own(p) {
        return Vec::new();
    }
    let Some(text) = box_text(p, slide_id, element).map(str::to_owned) else { return Vec::new() };
    let kind = kind_of(p, &text, bibles);
    if kind == Kind::Scripture || text.trim().is_empty() {
        return Vec::new();
    }
    let rejected = rejected_in(&p.spelling, slide_id, element);
    let protect = if live { unfinished_tail(&text) } else { 0 };
    let cx = Context { rejected: &rejected, song: song(net, p), ..Default::default() };
    let reference = p.reference.clone().unwrap_or_default();
    let mut cur = text;
    // (rule, at in the current text, before, after) for every change so far
    let mut made: Vec<(String, usize, String, String)> = Vec::new();
    // pass 0: the reference's own forms; then the house rules until nothing changes
    for pass_no in 0..=super::PASSES {
        let limit = cur.len() - protect;
        // the reference's own forms go first; the house rules leave what it keeps
        let found = if pass_no == 0 { preferred(&net.house, &reference, slide_id, element, &cur) } else { net.house.findings(&cur, kind, &cx) };
        let mut pass: Vec<Change> = found.into_iter().filter(|c| c.auto && c.at + c.before.len() <= limit && (pass_no == 0 || house_style(&c.rule) || !kept(&reference, &c.before)) && !rejected.iter().any(|(r, b)| *r == c.rule && *b == c.before)).collect();
        if pass.is_empty() {
            if pass_no == 0 {
                continue; // nothing the reference writes differently: on to the house rules
            }
            break;
        }
        pass.sort_by_key(|c| c.at);
        let next = super::apply(&cur, &pass);
        // earlier changes move with the text in front of them
        for m in &mut made {
            let shift: isize = pass.iter().filter(|c| c.at < m.1).map(|c| c.after.len() as isize - c.before.len() as isize).sum();
            m.1 = (m.1 as isize + shift) as usize;
        }
        let mut delta = 0isize;
        for c in &pass {
            made.push((c.rule.clone(), (c.at as isize + delta) as usize, c.before.clone(), c.after.clone()));
            delta += c.after.len() as isize - c.before.len() as isize;
        }
        cur = next;
    }
    if made.is_empty() {
        return Vec::new();
    }
    *box_text_mut(p, slide_id, element).expect("found above") = cur;
    made.into_iter()
        .map(|(rule, at, before, after)| {
            let c = Correction { slide_id: slide_id.to_owned(), element, rule, at: at as u32, before, after, auto: true, ..Default::default() };
            record(&mut p.spelling, c)
        })
        .collect()
}

/// Rules about how the church writes any text (typography, elisions, di- and ke-, a capital at the
/// start of a line, Shift slips): they apply to a reference's words too. The others (spellings,
/// God's pronouns, names) give way to the reference.
pub fn house_style(rule: &str) -> bool {
    ["punct.", "space.", "char.", "line.", "lines.", "elision.", "di.", "number.", "redup.", "caps.", "particle.", "proclitic."].iter().any(|p| rule.starts_with(p))
}

/// The reference writes this word (or every word of this phrase) as it stands: a word in `keep`, or a
/// word a place put there, letter for letter ("Ketiga-Nya" stays, a house rule may not make it "ketiganya").
fn kept(r: &LyricReference, before: &str) -> bool {
    // letter for letter, but for the first letter (a line may start with "Sorga"): "KeTiga-Nya" and
    // "Ketiga-nya" are not the reference's "Ketiga-Nya", so their own fixes still run
    let same = |a: &str, b: &str| {
        let (a, b) = (super::norm_apostrophe(a), super::norm_apostrophe(b));
        let tail = |s: &str| s.chars().skip(1).collect::<String>();
        a == b || (a.chars().next().map(|c| c.to_lowercase().to_string()) == b.chars().next().map(|c| c.to_lowercase().to_string()) && tail(&a) == tail(&b))
    };
    super::words(before).any(|(_, w)| {
        r.keep.iter().any(|k| same(k, w)) || r.places.iter().any(|p| super::words(&p.after).any(|(_, a)| super::norm_apostrophe(a) == super::norm_apostrophe(w)))
    })
}

/// Where `needle` stands as whole words in `text`, in order.
fn word_matches(text: &str, needle: &str) -> Vec<usize> {
    let boundary = |c: Option<char>| c.is_none_or(|c| !(c.is_alphanumeric() || c == '\'' || c == '’' || c == '-'));
    let mut out = Vec::new();
    let mut from = 0;
    while let Some(i) = text[from..].find(needle).map(|i| i + from) {
        if boundary(text[..i].chars().next_back()) && boundary(text[i + needle.len()..].chars().next()) {
            out.push(i);
        }
        from = i + needle.len().max(1);
    }
    out
}

/// What the reference writes another way, as automatic changes (rule "reference"): its places in this
/// box first, then its word forms.
fn preferred(house: &House, r: &LyricReference, slide_id: &str, element: u32, text: &str) -> Vec<Change> {
    let mut out = Vec::new();
    for p in r.places.iter().filter(|p| p.slide_id == slide_id && p.element == element && !p.before.is_empty() && p.before != p.after) {
        if let Some(&at) = word_matches(text, &p.before).get(p.occurrence as usize) {
            out.push(Change { rule: "reference".into(), at, before: p.before.clone(), after: p.after.clone(), auto: house.auto("reference") });
        }
    }
    for (at, w) in super::words(text) {
        if out.iter().any(|c| at >= c.at && at < c.at + c.before.len()) {
            continue; // inside a place
        }
        if let Some((_, to)) = r.prefer.iter().find(|(from, _)| super::norm_apostrophe(from) == super::norm_apostrophe(w)) {
            if to != w {
                out.push(Change { rule: "reference".into(), at, before: w.to_owned(), after: to.clone(), auto: house.auto("reference") });
            }
        }
    }
    out
}

/// Compose original -> intermediate and intermediate -> final edits. Both
/// sets occupy byte ranges in the intermediate text. Only overlapping ranges
/// belong to the same operator decision, even if the words repeat elsewhere.
fn compose_review(original: &str, first: Vec<Change>, last: &str, pass: Vec<Change>) -> Vec<Change> {
    if first.is_empty() { return pass; }
    struct Span {
        start: usize,
        end: usize,
        to_original: isize,
        to_final: isize,
        rule: String,
        auto: bool,
    }
    let mut spans = Vec::with_capacity(first.len() + pass.len());
    let mut shift = 0isize;
    for c in first {
        let start = c.at.checked_add_signed(shift).expect("ordered review changes");
        let delta = c.after.len() as isize - c.before.len() as isize;
        spans.push(Span { start, end: start + c.after.len(), to_original: -delta, to_final: 0, rule: c.rule, auto: c.auto });
        shift += delta;
    }
    for c in pass {
        spans.push(Span {
            start: c.at, end: c.at + c.before.len(), to_original: 0,
            to_final: c.after.len() as isize - c.before.len() as isize, rule: c.rule, auto: c.auto,
        });
    }
    spans.sort_by_key(|s| s.start);
    let mut spans = spans.into_iter().peekable();
    let (mut from, mut to) = (0isize, 0isize);
    let mut out = Vec::new();
    while let Some(mut span) = spans.next() {
        while let Some(next) = spans.next_if(|s| s.start < span.end || s.start == span.start) {
            span.end = span.end.max(next.end);
            span.to_original += next.to_original;
            span.to_final += next.to_final;
            // Never promote a tentative spelling to a settled reference.
            if !next.auto || span.auto && (next.rule == "reference" || matches!(span.rule.as_str(), "line.caps" | "space.double" | "char.hidden")) {
                span.rule = next.rule;
            }
            span.auto &= next.auto;
        }
        let at = span.start.checked_add_signed(from).expect("original position");
        let start = span.start.checked_add_signed(to).expect("final position");
        from += span.to_original;
        to += span.to_final;
        let before = &original[at..span.end.checked_add_signed(from).expect("original end")];
        let after = &last[start..span.end.checked_add_signed(to).expect("final end")];
        if before != after {
            out.push(Change { at, before: before.into(), after: after.into(), rule: span.rule, auto: span.auto });
        }
    }
    out
}

/// Independent changes anchored to the exact text the operator reviewed.
pub fn lyric_review(net: &Net, p: &Presentation, reference: &LyricReference) -> Vec<Correction> {
    let song = song(net, p);
    let mut result = Vec::new();
    for s in p.groups.iter().flat_map(|g| &g.slides).filter(|s| s.enabled) {
        for (i, e) in s.elements.iter().enumerate() {
            let Element::Text(t) = e else { continue };
            if kind_of(p, &t.text, &[]) != Kind::Lyric { continue; }
            let element = i as u32;
            let rejected = rejected_in(&p.spelling, &s.id, element);
            let mut context = Context { index: Some(&net.index), rejected: &rejected, song };
            let allowed = |c: &Change| !rejected.iter().any(|(r, b)| *r == c.rule && *b == c.before);
            let mut changes = preferred(&net.house, reference, &s.id, element, &t.text);
            changes.sort_by_key(|c| c.at);
            let mut end = 0;
            changes.retain(|c| {
                if c.at < end || !allowed(c) { return false; }
                end = c.at + c.before.len();
                true
            });
            let mut current = super::apply(&t.text, &changes);
            // Run locally on a copy. A later pass can now see a suffix, a
            // possessive or punctuation obscured by the first spelling error.
            // Check the spelling of tentative choices too. Consult other
            // songs only on the settled wording, never repeatedly on guesses.
            for _ in 0..2 * super::PASSES {
                let (auto, held): (Vec<_>, Vec<_>) = net.house.findings(&current, Kind::Lyric, &context).into_iter()
                    .filter(|c| c.before != c.after && (house_style(&c.rule) || !kept(reference, &c.before)))
                    .partition(|c| c.auto);
                let pass = if auto.is_empty() {
                    context.index = None;
                    held
                } else {
                    auto
                };
                if pass.is_empty() { break; }
                let next = super::apply(&current, &pass);
                changes = compose_review(&t.text, changes, &next, pass);
                if changes.is_empty() || next == current { break; }
                current = next;
            }
            for c in changes.into_iter().filter(allowed) {
                result.push(Correction {
                    slide_id: s.id.clone(), element, at: c.at as u32, before: c.before, after: c.after,
                    decided_by: if c.rule == "reference" { reference.source.clone() } else { String::new() },
                    rule: c.rule, ..Default::default()
                });
            }
        }
    }
    result
}

/// Every text box of `p`, as for an import or a paste. Returns the corrections recorded.
pub fn correct_presentation(net: &Net, p: &mut Presentation, bibles: &[&Bible]) -> Vec<Correction> {
    let targets: Vec<(String, u32)> = p
        .groups
        .iter()
        .flat_map(|g| g.slides.iter())
        .flat_map(|s| s.elements.iter().enumerate().filter(|(_, e)| matches!(e, Element::Text(_))).map(|(i, _)| (s.id.clone(), i as u32)))
        .collect();
    targets.iter().flat_map(|(s, e)| correct_box(net, p, s, *e, false, bibles)).collect()
}

/// Undoes corrections `ids`: each box gets its exact earlier text back where the correction still
/// stands, and the decision is kept so the same rule does not change it again in that box. Returns
/// the boxes changed; fails, changing nothing, when a correction is unknown or its text was edited.
pub fn undo(p: &mut Presentation, ids: &[u64]) -> Result<Vec<(String, u32)>, String> {
    let mut work = p.clone();
    let mut todo: Vec<Correction> = Vec::new();
    for id in ids {
        let c = work.spelling.corrections.iter().find(|c| c.id == *id).ok_or_else(|| format!("no correction {id}"))?;
        if !c.undone {
            todo.push(c.clone());
        }
    }
    // newest first: a later correction may sit inside an earlier one's text
    todo.sort_by(|a, b| b.id.cmp(&a.id));
    let mut changed = Vec::new();
    for c in todo {
        let text = box_text_mut(&mut work, &c.slide_id, c.element).ok_or_else(|| format!("no text box {} of slide {}", c.element, c.slide_id))?;
        let at = c.at as usize;
        let here = text.get(at..).is_some_and(|t| t.starts_with(&c.after));
        let at = if here {
            at
        } else {
            // the text moved: the occurrence nearest to where it was
            text.match_indices(&c.after).map(|(i, _)| i).min_by_key(|i| i.abs_diff(at)).ok_or_else(|| format!("the text of correction {} was changed since", c.id))?
        };
        text.replace_range(at..at + c.after.len(), &c.before);
        let delta = c.before.len() as isize - c.after.len() as isize;
        for o in work.spelling.corrections.iter_mut() {
            if o.id == c.id {
                o.undone = true;
            } else if !o.undone && o.slide_id == c.slide_id && o.element == c.element && o.at as usize > at {
                o.at = (o.at as isize + delta) as u32;
            }
        }
        let decision = Rejection { slide_id: c.slide_id.clone(), element: c.element, rule: c.rule.clone(), before: c.before.clone(), ..Default::default() };
        if !work.spelling.rejected.contains(&decision) {
            work.spelling.rejected.push(decision);
        }
        if !changed.contains(&(c.slide_id.clone(), c.element)) {
            changed.push((c.slide_id.clone(), c.element));
        }
    }
    *p = work;
    Ok(changed)
}

/// Applies a suggestion the operator accepted, when the text still reads `before` at `at`, and records
/// it like an automatic correction (auto: false).
pub fn accept(p: &mut Presentation, s: &Correction) -> Result<Correction, String> {
    let text = box_text_mut(p, &s.slide_id, s.element).ok_or_else(|| format!("no text box {} of slide {}", s.element, s.slide_id))?;
    let at = s.at as usize;
    if !text.get(at..).is_some_and(|t| t.starts_with(&s.before)) {
        return Err("the text changed since the suggestion".into());
    }
    text.replace_range(at..at + s.before.len(), &s.after);
    let decided_by = if s.decided_by.is_empty() { "operator".to_owned() } else { s.decided_by.clone() };
    Ok(record(&mut p.spelling, Correction { id: 0, auto: false, undone: false, decided_by, ..s.clone() }))
}

/// A held item decided against: the text stays as it is and the item is not suggested again.
pub fn reject(p: &mut Presentation, s: &Correction) {
    let decided_by = if s.decided_by.is_empty() { "operator".to_owned() } else { s.decided_by.clone() };
    let r = Rejection { slide_id: s.slide_id.clone(), element: s.element, rule: s.rule.clone(), before: s.before.clone(), decided_by };
    if !p.spelling.rejected.iter().any(|x| x.slide_id == r.slide_id && x.element == r.element && x.rule == r.rule && x.before == r.before) {
        p.spelling.rejected.push(r);
    }
}

/// Text that is not lyrics or scripture (announcements, prayer lists, liturgy with names) or holds a
/// phone or account number or an e-mail address. Kept as a mark on held items; since the owner's
/// decision of 2026-12-11 it no longer keeps them from the adjudicator.
pub fn private_text(kind: Kind, text: &str) -> bool {
    if kind == Kind::Other || text.contains('@') {
        return true;
    }
    // eight or more digits in one number, separators allowed: "0812-0000-0000", "1234567890"
    let mut digits = 0;
    let mut prev_digit = false;
    for c in text.chars() {
        if c.is_ascii_digit() {
            digits += 1;
            prev_digit = true;
            if digits >= 8 {
                return true;
            }
        } else if prev_digit && matches!(c, '-' | '.' | ' ') {
            prev_digit = false;
        } else {
            digits = 0;
            prev_digit = false;
        }
    }
    false
}

/// What an adjudicator decided about one held item.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Decision {
    Accept,
    Reject,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Verdict {
    pub decision: Decision,
    /// 0 to 1.
    pub confidence: f32,
    /// Kept with the record: "kidung.org KJ 1: dipuji", "model 0.93: the verb is passive here".
    pub reason: String,
}

/// A held item with what an adjudicator needs to judge it: the rule that raised it (`item.rule`), the
/// whole slide, the slides before and after it in the song, and the song's title. "dib’rikan-nya" needs
/// the line before ("damai kasih sukacita semua") to see that God gives.
#[derive(Debug, Clone, PartialEq)]
pub struct Held {
    pub item: Correction,
    pub title: String,
    /// Every text box of the item's slide, a blank line between boxes.
    pub slide: String,
    /// The slides before and after it in the document ("" at either end).
    pub previous: String,
    pub next: String,
}

/// The held items of `p` with their context (see [`suggestions`]).
pub fn held_items(net: &Net, p: &Presentation, bibles: &[&Bible]) -> Vec<Held> {
    let slides: Vec<&crate::model::Slide> = p.groups.iter().flat_map(|g| g.slides.iter()).collect();
    let text_of = |s: &crate::model::Slide| {
        s.elements
            .iter()
            .filter_map(|e| match e {
                Element::Text(t) if !t.text.trim().is_empty() => Some(t.text.as_str()),
                _ => None,
            })
            .collect::<Vec<_>>()
            .join("\n\n")
    };
    suggestions(net, p, bibles)
        .into_iter()
        .map(|item| {
            let i = slides.iter().position(|s| s.id == item.slide_id).unwrap_or(0);
            Held {
                title: p.name.clone(),
                slide: slides.get(i).map(|s| text_of(s)).unwrap_or_default(),
                previous: i.checked_sub(1).and_then(|j| slides.get(j)).map(|s| text_of(s)).unwrap_or_default(),
                next: slides.get(i + 1).map(|s| text_of(s)).unwrap_or_default(),
                item,
            }
        })
        .collect()
}

/// Decides held items at prep time without a person (the lyric-reference stage: web references first,
/// then a model verdict with confidence). It gets the presentation and its held items with their
/// context, and answers per item in the same order; None leaves an item undecided. Items marked
/// private are given too (owner, 2026-12-11: the church's texts hold nothing private).
pub trait Adjudicator {
    fn decide(&self, p: &Presentation, items: &[Held]) -> Vec<Option<Verdict>>;
}

/// The held items of `p` through `judge`: accepts at `min_confidence` or above are applied with a
/// record (Undo works as for any correction), rejects are remembered, and everything else stays as
/// typed and in the pre-service check. A pronoun change in a verified song is left to a person.
pub fn adjudicate(net: &Net, p: &mut Presentation, bibles: &[&Bible], judge: &dyn Adjudicator, min_confidence: f32) -> Vec<Correction> {
    let held: Vec<Held> = held_items(net, p, bibles);
    if held.is_empty() {
        return Vec::new();
    }
    let verdicts = judge.decide(p, &held);
    let items: Vec<Correction> = held.into_iter().map(|h| h.item).collect();
    // later items of a box first, so the offsets of earlier ones stay valid
    let mut order: Vec<usize> = (0..items.len()).collect();
    order.sort_by(|&a, &b| (&items[a].slide_id, items[a].element, std::cmp::Reverse(items[a].at)).cmp(&(&items[b].slide_id, items[b].element, std::cmp::Reverse(items[b].at))));
    let mut made = Vec::new();
    for i in order {
        let Some(Some(v)) = verdicts.get(i) else { continue };
        if v.confidence < min_confidence {
            continue;
        }
        let item = Correction { decided_by: v.reason.clone(), ..items[i].clone() };
        match v.decision {
            Decision::Reject => reject(p, &item),
            Decision::Accept => {
                let mut trial = p.clone();
                if accept(&mut trial, &item).is_err() {
                    continue; // an overlapping item changed the text first
                }
                let (Some(old), Some(new)) = (box_text(p, &item.slide_id, item.element), box_text(&trial, &item.slide_id, item.element)) else { continue };
                if p.verified && !super::pronoun_swaps(old, new).is_empty() {
                    continue;
                }
                made.push(trial.spelling.corrections.last().cloned().expect("just recorded"));
                *p = trial;
            }
        }
    }
    made
}

/// A deck of the Presentations library: the PowerPoint, PDF or Canva file of a speaker. Its words are
/// the speaker's, so no rule corrects them or comments on them (owner, 2026-12-19).
pub fn speakers_own(p: &Presentation) -> bool {
    p.library.eq_ignore_ascii_case("ppt")
}

/// The suggestions for `p`: the held rules on every text box (minus what the operator undid there),
/// and for scripture a box that differs from its Bible, with that Bible's wording as the fix. The text
/// kept with a page of a file is not checked.
pub fn suggestions(net: &Net, p: &Presentation, bibles: &[&Bible]) -> Vec<Correction> {
    let mut out = Vec::new();
    if speakers_own(p) {
        return out;
    }
    let song = song(net, p);
    for g in &p.groups {
        for s in &g.slides {
            for (i, e) in s.elements.iter().enumerate() {
                let Element::Text(t) = e else { continue };
                if t.text.trim().is_empty() {
                    continue;
                }
                let element = i as u32;
                let kind = kind_of(p, &t.text, bibles);
                if kind == Kind::Scripture {
                    out.extend(scripture_suggestion(p, &s.id, element, &t.text, bibles));
                    continue;
                }
                let rejected = rejected_in(&p.spelling, &s.id, element);
                let cx = Context { index: Some(&net.index), rejected: &rejected, song };
                let reference = p.reference.clone().unwrap_or_default();
                let private = private_text(kind, &t.text);
                for c in net.house.findings(&t.text, kind, &cx).into_iter().filter(|c| !c.auto && (house_style(&c.rule) || !kept(&reference, &c.before))) {
                    out.push(Correction { slide_id: s.id.clone(), element, rule: c.rule, at: c.at as u32, before: c.before, after: c.after, private, ..Default::default() });
                }
            }
        }
    }
    out
}

const LABELS: [&str; 8] = ["pemimpin", "jemaat", "bersama", "semua", "pria", "wanita", "liturgis", "pendeta"];

/// The verse text of a scripture box (after a speaker label, before the reference line) and where it
/// starts.
fn verse_body(text: &str) -> Option<(usize, &str)> {
    let mut start = 0;
    let mut end = text.len();
    let mut pos = 0;
    for line in text.split_inclusive('\n') {
        let l = line.trim();
        if pos == start && LABELS.contains(&l.trim_end_matches(':').trim().to_lowercase().as_str()) {
            start = pos + line.len();
        } else if reference_line(l).is_some() {
            end = pos;
            break;
        }
        pos += line.len();
    }
    let body = text.get(start..end)?.trim_end();
    (!body.trim().is_empty()).then_some((start, body))
}

fn scripture_suggestion(p: &Presentation, slide_id: &str, element: u32, text: &str, bibles: &[&Bible]) -> Option<Correction> {
    let (at, body) = verse_body(text)?;
    let ps = passages(p, text);
    match scripture_check(body, bibles, &ps) {
        Scripture::Differs { bible, fixed, .. } => Some(Correction {
            slide_id: slide_id.to_owned(),
            element,
            rule: format!("scripture.{}", bible.to_lowercase()),
            at: at as u32,
            before: body.to_owned(),
            after: fixed,
            ..Default::default()
        }),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::{Group, ReferencePlace, Slide, TextBox};
    use std::sync::OnceLock;

    fn data() -> std::path::PathBuf {
        std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../data")
    }

    fn net() -> &'static Net {
        static N: OnceLock<Net> = OnceLock::new();
        N.get_or_init(|| Net::new(House::load(&data()).expect("data/spelling"), &Library::default()))
    }

    /// An invented Bible in Indonesian: no copyrighted text in the repository.
    fn bible() -> &'static Bible {
        static B: OnceLock<Bible> = OnceLock::new();
        B.get_or_init(|| serde_json::from_str(&std::fs::read_to_string(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/data/bible-id.json")).unwrap()).unwrap())
    }

    fn doc(library: &str, name: &str, texts: &[&str]) -> Presentation {
        let slides = texts
            .iter()
            .enumerate()
            .map(|(i, t)| Slide { id: format!("s{i}"), enabled: true, elements: vec![Element::Text(TextBox { text: (*t).into(), ..Default::default() })], ..Default::default() })
            .collect();
        Presentation { id: "p".into(), name: name.into(), library: library.into(), groups: vec![Group { id: "g".into(), slides, ..Default::default() }], ..Default::default() }
    }

    fn text(p: &Presentation, slide: &str) -> String {
        box_text(p, slide, 0).unwrap().to_owned()
    }

    #[test]
    fn the_words_of_a_speakers_file_are_left_alone() {
        let n = net();
        let words = "Yesus mati dikalvari. Gereja kami memakai ISO 9001";
        let mut p = doc("PPT", "Khotbah", &[words]);
        p.groups[0].slides[0].source_text = Some(crate::model::SourceText { paragraphs: vec![words.into()], clicks: Vec::new() });
        assert!(suggestions(n, &p, &[]).is_empty(), "{:?}", suggestions(n, &p, &[]));
        assert!(correct_presentation(n, &mut p, &[]).is_empty());
        assert_eq!(text(&p, "s0"), words);
        // also a page of a file in another library
        p.library = "Others".into();
        p.groups[0].slides[0].elements = vec![Element::Image { group: String::new(), name: "Slide".into(), rect: [0.0; 4], path: String::new(), opacity: 1.0 }];
        assert!(suggestions(n, &p, &[]).is_empty(), "{:?}", suggestions(n, &p, &[]));
        // An announcement typed here is checked. An abbreviation in it is no mistake.
        let typed = suggestions(n, &doc("Others", "Warta", &[words]), &[]);
        assert!(typed.iter().all(|c| c.before != "ISO"), "{typed:?}");
        assert!(!correct_presentation(n, &mut doc("Others", "Warta", &[words]), &[]).is_empty());
    }

    // Lines from the church's library.

    #[test]
    fn typing_corrects_finished_words_only() {
        let n = net();
        let mut p = doc("Song", "Indah RencanaMu", &["Indah rencanaMu"]);
        // still typing the word: nothing changes
        assert!(correct_box(n, &mut p, "s0", 0, true, &[]).is_empty());
        assert_eq!(text(&p, "s0"), "Indah rencanaMu");
        // a space finishes it; the space stays
        let mut p = doc("Song", "Indah RencanaMu", &["Indah rencanaMu "]);
        let made = correct_box(n, &mut p, "s0", 0, true, &[]);
        assert_eq!(text(&p, "s0"), "Indah rencana-Mu ");
        assert_eq!((made[0].rule.as_str(), made[0].before.as_str(), made[0].after.as_str(), made[0].at), ("god.hyphen", "rencanaMu", "rencana-Mu", 6));
        // "di" before a word still being typed waits for it
        let mut p = doc("Song", "x", &["Rajaku di tinggikan"]);
        assert!(correct_box(n, &mut p, "s0", 0, true, &[]).is_empty());
        let mut p = doc("Song", "x", &["Rajaku di tinggikan\n"]);
        correct_box(n, &mut p, "s0", 0, true, &[]);
        assert_eq!(text(&p, "s0"), "Rajaku ditinggikan\n");
    }

    #[test]
    fn undo_restores_the_text_and_is_remembered() {
        let n = net();
        let mut p = doc("Song", "x", &["Kau buatku hidup dihadapanMu, kasihMu"]);
        let made = correct_presentation(n, &mut p, &[]);
        assert_eq!(text(&p, "s0"), "Kau buatku hidup di hadapan-Mu, kasih-Mu");
        let ids: Vec<u64> = made.iter().map(|c| c.id).collect();
        assert_eq!(undo(&mut p, &ids).unwrap(), vec![("s0".to_owned(), 0)]);
        assert_eq!(text(&p, "s0"), "Kau buatku hidup dihadapanMu, kasihMu");
        assert!(p.spelling.corrections.iter().all(|c| c.undone));
        // the next edit of the box does not make them again
        assert!(correct_presentation(n, &mut p, &[]).is_empty());
        assert_eq!(text(&p, "s0"), "Kau buatku hidup dihadapanMu, kasihMu");
        // a text edited since cannot be undone silently
        let mut q = doc("Song", "x", &["kasihMu besar"]);
        let made = correct_presentation(n, &mut q, &[]);
        *box_text_mut(&mut q, "s0", 0).unwrap() = "rahmat besar".into();
        assert!(undo(&mut q, &[made[0].id]).is_err());
    }

    #[test]
    fn scripture_is_compared_never_corrected() {
        let n = net();
        let tb = bible();
        let ps = parse_reference("Roma 5:8").unwrap();
        let style = TextBox::default();
        let opts = crate::bible::SlideOptions::default();
        let mut made = crate::bible::scripture_presentation(tb, &ps, "r", "Ayat", &style, &opts);
        let before = serde_json::to_string(&made.groups).unwrap();
        assert!(correct_presentation(n, &mut made, &[tb]).is_empty());
        assert_eq!(serde_json::to_string(&made.groups).unwrap(), before);
        // a verse typed by hand with a typo: no change, a suggestion with the Bible's wording
        let mut typed = doc("Ayat", "Roma 5_8 (TJB)", &["Allah menunjukan kasih-Nya kepada kita: Kristus mati untuk kita ketika kita masih jauh dari-Nya.\nRoma 5:8"]);
        assert!(correct_presentation(n, &mut typed, &[tb]).is_empty());
        let s = suggestions(n, &typed, &[tb]);
        assert_eq!(s.len(), 1);
        assert_eq!(s[0].rule, "scripture.uji");
        assert!(s[0].after.contains("menunjukkan") && s[0].before.contains("menunjukan"));
        let accepted = accept(&mut typed, &s[0]).unwrap();
        assert!(!accepted.auto && text(&typed, "s0").starts_with("Allah menunjukkan"));
        assert!(text(&typed, "s0").ends_with("\nRoma 5:8"));
    }

    #[test]
    fn an_announcement_in_a_scripture_presentation_is_corrected() {
        let n = net();
        let mut p = doc("Ayat", "Kejadian 1_1 (TJB)", &["Outing usinda akan di adakan pada", "Pada awalnya Allah membuat langit dan bumi.\nKejadian 1:1"]);
        p.bible_reference = Some("Kejadian 1:1 TJB".into());
        correct_presentation(n, &mut p, &[bible()]);
        assert_eq!(text(&p, "s0"), "Outing usinda akan diadakan pada");
        assert_eq!(text(&p, "s1"), "Pada awalnya Allah membuat langit dan bumi.\nKejadian 1:1");
        // Bibles not loaded yet: a scripture presentation is left alone
        let mut q = doc("Ayat", "Kejadian 1_1 (TJB)", &["Outing usinda akan di adakan pada"]);
        q.bible_reference = Some("Kejadian 1:1 TJB".into());
        assert!(correct_presentation(n, &mut q, &[]).is_empty());
    }

    #[test]
    fn suggestions_hold_what_is_not_automatic() {
        let n = net();
        let mut p = doc("Song", "x", &["Ku ingin kau Tuhan", "Kau tebus kami"]);
        let s = suggestions(n, &p, &[]);
        assert!(s.iter().any(|c| c.rule == "god.kau" && c.after == "Kau"));
        assert!(s.iter().any(|c| c.rule == "proclitic.join.root" && c.after == "Kautebus"));
        let first = s.iter().find(|c| c.rule == "proclitic.join.root").unwrap().clone();
        accept(&mut p, &first).unwrap();
        assert_eq!(text(&p, "s1"), "Kautebus kami");
        assert!(accept(&mut p, &first).is_err(), "the text no longer has it");
    }

    struct Judge(Vec<(&'static str, Decision, f32)>);
    impl Adjudicator for Judge {
        fn decide(&self, _: &Presentation, items: &[Held]) -> Vec<Option<Verdict>> {
            items
                .iter()
                .map(|h| self.0.iter().find(|(rule, ..)| *rule == h.item.rule).map(|(_, d, c)| Verdict { decision: *d, confidence: *c, reason: format!("test {c}") }))
                .collect()
        }
    }

    #[test]
    fn the_adjudicator_decides_held_items() {
        let n = net();
        let mut p = doc("Song", "x", &["Kau tebus kami", "Ada dibangsa ini", "Ku ingin kau Tuhan"]);
        let judge = Judge(vec![("proclitic.join.root", Decision::Accept, 0.95), ("god.kau", Decision::Reject, 0.9), ("di.split.noun", Decision::Accept, 0.4)]);
        let made = adjudicate(n, &mut p, &[], &judge, 0.8);
        assert_eq!(text(&p, "s0"), "Kautebus kami");
        assert_eq!(made.len(), 1);
        assert_eq!((made[0].rule.as_str(), made[0].decided_by.as_str()), ("proclitic.join.root", "test 0.95"));
        // rejected: kept as typed and no longer suggested; undecided items stay as typed and suggested
        assert_eq!(text(&p, "s2"), "Ku ingin kau Tuhan");
        assert_eq!(text(&p, "s1"), "Ada dibangsa ini");
        let left = suggestions(n, &p, &[]);
        assert!(left.iter().all(|c| c.rule != "god.kau" && c.rule != "proclitic.join.root"));
        assert!(left.iter().any(|c| c.rule == "di.split.noun"));
        // an adjudicated change undoes like any other
        undo(&mut p, &[made[0].id]).unwrap();
        assert_eq!(text(&p, "s0"), "Kau tebus kami");
    }

    #[test]
    fn private_text_is_marked_and_still_adjudicated() {
        // owner, 2026-12-11: announcements and prayer lists may go to the adjudicator; the mark stays as data
        struct Count(std::cell::Cell<usize>);
        impl Adjudicator for Count {
            fn decide(&self, _: &Presentation, items: &[Held]) -> Vec<Option<Verdict>> {
                self.0.set(self.0.get() + items.iter().filter(|h| h.item.private).count());
                vec![None; items.len()]
            }
        }
        let n = net();
        let mut p = doc("Others", "Pokok Doa", &["Pendaftaran ke Ibu Sari (0812-0000-0000)", "Doakan Bpk. Budi yg sakit,\nTuhan kuatkan dia dengan kasih-mu"]);
        let held = suggestions(n, &p, &[]);
        assert!(!held.is_empty() && held.iter().all(|c| c.private));
        let judge = Count(std::cell::Cell::new(0));
        adjudicate(n, &mut p, &[], &judge, 0.8);
        assert_eq!(judge.0.get(), held.len());
        assert!(private_text(Kind::Lyric, "hubungi 0812 0000 0000"));
        assert!(!private_text(Kind::Lyric, "Mazmur 23:1-6"));
    }


    #[test]
    fn reference_places_and_the_ketiga_exception() {
        let n = net();
        // Hormat Bagi Allah Bapa (KPPK 391): the hymnal writes "Ketiga-Nya yang Esa"
        let mut p = doc("Song", "Hormat", &["Haleluya Haleluya\nKetiga-Nya yang Esa", "Haleluya Haleluya\nKetiga-nya yang esa", "Di hari yang beku\nHari yang baru"]);
        p.reference = Some(LyricReference {
            source: "https://alkitab.app/KPPK/391".into(),
            keep: vec!["Ketiga-Nya".into(), "Esa".into()],
            places: vec![
                ReferencePlace { slide_id: "s1".into(), element: 0, before: "Ketiga-nya yang esa".into(), after: "Ketiga-Nya yang Esa".into(), occurrence: 0 },
                // only the first "hari" of the box: the second stays
                ReferencePlace { slide_id: "s2".into(), element: 0, before: "hari".into(), after: "hati".into(), occurrence: 0 },
            ],
            ..Default::default()
        });
        let made = correct_presentation(n, &mut p, &[]);
        assert_eq!(text(&p, "s0"), "Haleluya Haleluya\nKetiga-Nya yang Esa");
        assert_eq!(text(&p, "s1"), "Haleluya Haleluya\nKetiga-Nya yang Esa");
        assert_eq!(text(&p, "s2"), "Di hati yang beku\nHari yang baru");
        assert_eq!(made.iter().filter(|c| c.rule == "reference").count(), 2);
        // a place fixes God's case; the house style (elision, di- joined) still applies to the word
        let mut q = doc("Song", "Natal", &["Damai kasih sukacita semua\ndi brikan-nya bagi kita"]);
        q.reference = Some(LyricReference {
            source: "x".into(),
            places: vec![ReferencePlace { slide_id: "s0".into(), element: 0, before: "brikan-nya".into(), after: "brikan-Nya".into(), occurrence: 0 }],
            ..Default::default()
        });
        correct_presentation(n, &mut q, &[]);
        assert_eq!(text(&q, "s0"), "Damai kasih sukacita semua\nDib’rikan-Nya bagi kita");
        // the house rule that would write "ketiganya" is neither applied nor suggested
        assert!(suggestions(n, &p, &[]).iter().all(|c| !c.after.to_lowercase().contains("ketiganya")), "{:?}", suggestions(n, &p, &[]));
        // undone, a place is not made again
        let id = made.iter().find(|c| c.before == "hari").unwrap().id;
        undo(&mut p, &[id]).unwrap();
        correct_presentation(n, &mut p, &[]);
        assert_eq!(text(&p, "s2"), "Di hari yang beku\nHari yang baru");
    }

    #[test]
    fn a_lyric_reference_comes_first() {
        let n = net();
        let mut p = doc("Song", "x", &["Bapa di sorga, kau besar"]);
        p.reference = Some(LyricReference { source: "https://example.org/lagu".into(), keep: vec!["sorga".into()], prefer: vec![("kau".into(), "Kau".into())], ..Default::default() });
        let made = correct_presentation(n, &mut p, &[]);
        assert_eq!(text(&p, "s0"), "Bapa di sorga, Kau besar");
        assert!(made.iter().any(|c| c.rule == "reference"));
        // without the reference, KBBI's form (owner): sorga becomes surga
        let mut q = doc("Song", "x", &["Bapa di sorga, kau besar"]);
        correct_presentation(n, &mut q, &[]);
        assert_eq!(text(&q, "s0"), "Bapa di surga, kau besar");
    }

    // Owner check, "Natal yang Indah": God gives the peace, love and joy. The elision gets its apostrophe
    // first, then the di- rule joins; whether "-nya" is God's is the reference's or adjudicator's call.
    #[test]
    fn one_review_offers_the_finished_spelling_at_the_original_position() {
        let n = net();
        let input = "di bebaskan\ndi bangkit kan\nKasih Mu, aku di  bebaskan\nanugrah Mu";
        let expected = "Dibebaskan\nDibangkitkan\nKasih-Mu, aku dibebaskan\nAnugerah-Mu";
        let mut p = doc("Song", "x", &[input]);
        let review = lyric_review(n, &p, &LyricReference::default());
        assert_eq!(text(&p, "s0"), input);
        assert!(review.iter().all(|c| !c.auto && c.decided_by.is_empty()));
        assert_eq!(review.len(), 5, "{review:?}");
        assert_eq!((&*review[0].before, &*review[0].after), ("di bebaskan", "Dibebaskan"));
        assert_eq!((&*review[1].before, &*review[1].after), ("di bangkit kan", "Dibangkitkan"));
        for c in review.iter().rev() {
            accept(&mut p, c).unwrap();
        }
        assert_eq!(text(&p, "s0"), expected);
        assert!(lyric_review(n, &p, &LyricReference::default()).is_empty());
    }

    #[test]
    fn review_checks_its_own_suggestions_without_automatically_accepting_them() {
        let n = net();
        let mut p = doc("Song", "x", &["Muzizat terjadi", "KASIH-MU besar", "RAJA-KU baik"]);
        let review = lyric_review(n, &p, &LyricReference::default());
        assert!(review.iter().all(|c| !c.auto));
        for c in review.iter().rev() { accept(&mut p, c).unwrap(); }
        assert_eq!(text(&p, "s0"), "Mukjizat terjadi");
        assert_eq!(text(&p, "s1"), "Kasih-Mu besar");
        assert_eq!(text(&p, "s2"), "Rajaku baik");
        assert!(lyric_review(n, &p, &LyricReference::default()).is_empty());
    }

    #[test]
    fn a_reference_cannot_reintroduce_a_separated_passive_or_reverse_a_house_spelling() {
        let p = doc("Song", "x", &["Aku dibebaskan", "Dia dimampukan", "Semua di bangsa ini"]);
        let r = LyricReference {
            source: "hymnal".into(),
            places: vec![ReferencePlace { slide_id: "s0".into(), before: "dibebaskan".into(), after: "di bebaskan".into(), ..Default::default() }],
            ..Default::default()
        };
        let mut h = House::load(&data()).unwrap();
        h.learn(["dibangsa", "dimampukan"]);
        let n = Net::new(h, &Library::default());
        let suggestions = lyric_review(&n, &p, &r);
        assert!(!suggestions.iter().any(|c| c.rule == "reference" || c.rule.starts_with("di.")), "{suggestions:?}");
    }

    #[test]
    fn review_anchors_repeated_words_after_a_reference_and_respects_ignored_changes() {
        let n = net();
        let raw = "S’bab aku terlepas dan di bebaskan, di bebaskan";
        let mut p = doc("Song", "x", &[raw]);
        let r = LyricReference {
            source: "hymnal".into(),
            places: vec![ReferencePlace { slide_id: "s0".into(), before: "terlepas".into(), after: "di bangkit kan".into(), ..Default::default() }],
            ..Default::default()
        };
        let changes = lyric_review(n, &p, &r);
        let reference = changes.iter().find(|c| c.decided_by == "hymnal").unwrap();
        assert_eq!(reference.after, "dibangkitkan");
        let joins: Vec<_> = changes.iter().filter(|c| c.before == "di bebaskan").collect();
        assert_eq!(joins.len(), 2);
        assert_eq!(joins[0].at as usize, raw.find("di bebaskan").unwrap());
        assert_eq!(joins[1].at as usize, raw.rfind("di bebaskan").unwrap());
        reject(&mut p, joins[1]);
        assert!(!lyric_review(n, &p, &r).iter().any(|c| c.before == "di bebaskan"));
        accept(&mut p, reference).unwrap();
        assert!(text(&p, "s0").contains("dibangkitkan dan di bebaskan, di bebaskan"));
    }

    #[test]
    fn chained_fixes_and_a_held_pronoun_with_its_context() {
        let n = net();
        let mut p = doc("Song", "Natal yang Indah", &["Malam kudus, sunyi senyap", "damai kasih sukacita semua\ndi brikan-nya bagi kita", "Haleluya"]);
        let made = correct_presentation(n, &mut p, &[]);
        assert_eq!(text(&p, "s1"), "Damai kasih sukacita semua\nDib’rikan-nya bagi kita");
        let rules: Vec<&str> = made.iter().map(|c| c.rule.as_str()).collect();
        assert!(rules.contains(&"elision.missing") && rules.contains(&"di.join.suffix"), "{rules:?}");
        let held = held_items(n, &p, &[]);
        let nya = held.iter().find(|h| h.item.rule == "god.lowercase").expect("a held -Nya");
        assert_eq!((nya.item.before.as_str(), nya.item.after.as_str()), ("Dib’rikan-nya", "Dib’rikan-Nya"));
        assert_eq!(nya.title, "Natal yang Indah");
        assert_eq!(nya.slide, "Damai kasih sukacita semua\nDib’rikan-nya bagi kita");
        assert_eq!((nya.previous.as_str(), nya.next.as_str()), ("Malam kudus, sunyi senyap", "Haleluya"));
        // the chain undoes step by step like any corrections
        undo(&mut p, &made.iter().map(|c| c.id).collect::<Vec<_>>()).unwrap();
        assert_eq!(text(&p, "s1"), "damai kasih sukacita semua\ndi brikan-nya bagi kita");
    }

    #[test]
    fn the_unfinished_tail() {
        assert_eq!(unfinished_tail("kasih"), 5);
        assert_eq!(unfinished_tail("ya kasih-"), 6);
        assert_eq!(unfinished_tail("ya kasih  "), 2);
        assert_eq!(unfinished_tail("ya kasih,"), 0);
        assert_eq!(unfinished_tail(""), 0);
    }
}
