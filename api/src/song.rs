//! Pasted lyrics made into a song (ProposeSong): sections from labels or blank-line blocks, a block that
//! comes back played again, slides of a few lines each, the library's own text style, and the spelling
//! net over all of it. Nothing is saved here; the client saves the proposal with a replace edit.

use crate::library::{Library, error};
use crate::pb::{self, ErrorCode};
use crate::{convert, scripture};
use engine::model::{self as m, Element};
use std::collections::HashMap;

type Label = (&'static str, Option<u32>);
type Sections = (Vec<(String, Vec<String>)>, Vec<usize>);

// The gateway requires explicit merge IDs. The booth alone knows which
// cues have operator data or are referenced from another document.
fn merge_plan_pages(lib: &Library, doc: &m::Presentation, saved: &mut pb::Presentation, input: &pb::Presentation, deletes: &[String]) -> Option<()> {
    use std::collections::{HashMap, HashSet};
    let incoming: HashMap<_, _> = input.groups.iter().flat_map(|g| g.slides.iter().map(move |s| (s.id.as_str(), (g.id.as_str(), s)))).collect();
    let removed: HashSet<_> = doc.groups.iter().flat_map(|g| &g.slides).map(|s| s.id.as_str())
        .filter(|id| !incoming.contains_key(id)).collect();
    let deleted: HashSet<_> = deletes.iter().map(String::as_str).collect();
    if !doc.groups.iter().flat_map(|g| &g.slides).map(|s| s.id.as_str())
        .filter(|id| removed.contains(id) && deleted.contains(id)).eq(deletes.iter().map(String::as_str))
    { return None; }
    if removed.is_empty() { return Some(()); }
    let linked = |id: &str| removed.contains(id);
    let pinned = |item: &m::PlaylistItem| {
        let m::PlaylistItem::Presentation { presentation_id: Some(id), slide_range: Some(r), .. } = item else { return false };
        id == &doc.id && (r.first_slide_id.as_deref().is_some_and(linked) || r.last_slide_id.as_deref().is_some_and(linked)
            || r.slide_order.iter().any(|id| linked(id)) || !r.verses.is_empty())
    };
    fn playlist(nodes: &[m::PlaylistNode], pinned: &impl Fn(&m::PlaylistItem) -> bool) -> bool {
        nodes.iter().any(|n| n.items.iter().any(pinned) || playlist(&n.children, pinned))
    }
    if playlist(lib.playlists(), &pinned)
        || lib.templates.iter().any(|t| t.doc.segments.iter().flat_map(|s| &s.items).any(|i| pinned(&i.kind)))
        || lib.rundowns.iter().any(|r| {
            r.doc.segments.iter().flat_map(|s| s.before.iter().chain(&s.after)).any(|i| pinned(&i.kind))
                || r.doc.progress.resume.as_ref().is_some_and(|m| m.presentation_id == doc.id && linked(&m.slide_id))
        })
        || doc.reference.iter().flat_map(|r| &r.places).any(|p| linked(&p.slide_id))
        || doc.spelling.rejected.iter().any(|p| linked(&p.slide_id))
        || doc.groups.iter().flat_map(|g| &g.slides).any(|s| s.lyric_languages.as_ref().is_some_and(|l| linked(&l.continuation_of)))
    { return None; }
    fn lyric(s: &pb::Slide) -> Option<&str> {
        if s.lyric_languages.is_some() { return None; }
        let mut boxes = s.elements.iter().filter_map(|e| match &e.kind {
            Some(pb::element::Kind::Text(t)) if t.name != m::FIXED_TEMPLATE_TEXT => Some(t.text.as_str()),
            _ => None,
        });
        let text = boxes.next()?;
        (boxes.next().is_none() && !text.trim().is_empty()).then_some(text)
    }
    for group in &mut saved.groups {
        let mut previous = None;
        for slide in &group.slides {
            if !linked(&slide.id) {
                previous = Some(slide);
                continue;
            }
            // A deletion is separate from a merge. It can remove the first
            // page, but only if a lyric remains and we can check the style
            // against another authored cue. Never remove an entire part.
            let left = if deleted.contains(slide.id.as_str()) {
                if !input.groups.iter().any(|g| g.id == group.id && g.slides.iter().any(|s| lyric(s).is_some())) {
                    return None;
                }
                group.slides.iter().find(|s| !linked(&s.id) && lyric(s).is_some())?
            } else {
                let left = previous?;
                let &(group_id, merged) = incoming.get(left.id.as_str())?;
                let text = lyric(merged)?;
                if group_id != group.id || text == lyric(left)? || text.lines().filter(|l| !l.trim().is_empty()).count() < 2 {
                    return None;
                }
                left
            };
            if slide.enabled != left.enabled || !slide.label.is_empty() || !slide.notes.is_empty()
                || slide.completion.is_some() || slide.source_text.is_some() || !slide.pptx_phases.is_empty()
                || slide.pptx_alpha || !slide.pptx_audio.is_empty() || !slide.pptx_track.is_empty()
                || slide.background != left.background || slide.transition != left.transition || slide.size != left.size
                || slide.actions.iter().any(|a| !matches!(&a.kind, Some(pb::action::Kind::AudienceLook(_) | pb::action::Kind::StageLayout(_))) || !left.actions.contains(a))
            { return None; }
            lyric(slide)?;
            // Fixed captions must still exist on the surviving slide. No media,
            // additional text layers or operator formatting can disappear.
            for e in &slide.elements {
                let Some(pb::element::Kind::Text(t)) = &e.kind else { return None; };
                if t.name == m::FIXED_TEMPLATE_TEXT {
                    if !left.elements.contains(e) { return None; }
                } else {
                    let mut style = t.clone();
                    style.text = lyric(left)?.to_owned();
                    if !left.elements.iter().any(|l| matches!(&l.kind, Some(pb::element::Kind::Text(other)) if other == &style)) { return None; }
                }
            }
        }
        group.slides.retain(|s| !linked(&s.id));
    }
    Some(())
}

/// Keep every existing section and cue in order. Only the booth supplies the
/// appearance of an inserted page. Never copy timers, notes or auto-advance.
fn insert_plan_pages(saved: &mut pb::Presentation, input: &pb::Presentation) -> Option<()> {
    use pb::element::Kind::Text;
    use std::collections::HashSet;
    let valid = |id: &str| !id.is_empty() && id.len() <= 96
        && id.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'_' || c == b'-');
    let original = std::mem::take(&mut saved.groups);
    let mut group_ids: HashSet<_> = original.iter().map(|g| g.id.as_str()).collect();
    let mut page_ids: HashSet<_> = original.iter().flat_map(|g| g.slides.iter().map(|s| s.id.as_str())).collect();
    let style = |page: &pb::Slide| page.elements.iter().any(|e| matches!(&e.kind,
        Some(Text(t)) if t.name != m::FIXED_TEMPLATE_TEXT && !t.text.trim().is_empty()));
    let first = original.iter().flat_map(|g| &g.slides).find(|s| style(s))?;
    let selected = saved.arrangements.iter_mut().find(|a| Some(&a.id) == saved.selected_arrangement.as_ref());
    let mut order = selected.map(|a| &mut a.groups);
    let mut prior = original.iter().peekable();
    for draft in &input.groups {
        let old = prior.next_if(|g| g.id == draft.id);
        let mut group = if let Some(group) = old {
            group.clone()
        } else {
            if !valid(&draft.id) || !group_ids.insert(&draft.id) || draft.name.trim().is_empty()
                || draft.slides.is_empty() { return None; }
            // Match desktop rebuild: definitions have no playback position.
            // Only the selected library arrangement gains the part, once at the end.
            if let Some(ids) = &mut order { ids.push(draft.id.clone()); }
            let kind = draft.name.split(' ').next();
            let color = original.iter().find(|g| g.color.len() == 4 && g.name.split(' ').next() == kind)
                .map(|g| g.color.clone()).unwrap_or_default();
            pb::Group { id: draft.id.clone(), name: draft.name.clone(), color, ..Default::default() }
        };
        let mut pages = old.into_iter().flat_map(|g| &g.slides).peekable();
        // As in desktop rebuild, use the preceding lyric in this part or
        // the first lyric of the song if this is the part's first slide.
        let mut template = first;
        group.slides.clear();
        for page in &draft.slides {
            if let Some(existing) = pages.next_if(|s| s.id == page.id) {
                if style(existing) { template = existing; }
                group.slides.push(existing.clone());
                continue;
            }
            if !valid(&page.id) || !page_ids.insert(&page.id) { return None; }
            let [pb::Element { kind: Some(Text(added)) }] = page.elements.as_slice() else { return None; };
            if added.text.trim().is_empty() || added.name == m::FIXED_TEMPLATE_TEXT { return None; }
            let mut found = false;
            let elements = template.elements.iter().filter(|e| match &e.kind {
                Some(Text(t)) if t.name == m::FIXED_TEMPLATE_TEXT => true,
                Some(Text(t)) if !found && !t.text.trim().is_empty() => { found = true; true },
                _ => false,
            }).cloned().collect();
            let actions = template.actions.iter().filter(|a| matches!(&a.kind,
                Some(pb::action::Kind::AudienceLook(_) | pb::action::Kind::StageLayout(_)))).cloned().collect();
            group.slides.push(pb::Slide {
                id: page.id.clone(), enabled: true, elements, actions,
                size: template.size.clone(), background: template.background.clone(),
                transition: template.transition.clone(), ..Default::default()
            });
        }
        if pages.next().is_some() { return None; }
        saved.groups.push(group);
    }
    prior.next().is_none().then_some(())
}

/// Only the booth can supply layers and cue actions. Merge the PIC's words
/// against the exact local revision before the normal Live and save checks.
pub(crate) fn plan_edit(lib: &Library, edit: &mut pb::EditPresentation) -> Result<(), pb::Error> {
    let invalid = || error(ErrorCode::Rejected, "Keep the song sections and slide boundaries from myPresenter.");
    let [pb::PresentationOp { op: Some(pb::presentation_op::Op::Replace(input)) }] = edit.ops.as_mut_slice() else {
        return Err(invalid());
    };
    if input.id != edit.id || !matches!(input.library.as_str(), "Song" | "SING") || input.deck.is_some() {
        return Err(invalid());
    }
    let entry = lib.presentation(&edit.id);
    let revision = entry.map_or(0, |e| e.revision);
    if revision != edit.base_revision {
        let mut err = error(ErrorCode::StaleRevision, "The library version changed.");
        err.current_revision = revision;
        return Err(err);
    }
    let Some(entry) = entry else {
        if !edit.deleted_slide_ids.is_empty() { return Err(invalid()); }
        // Match a desktop paste even when a server worker prepared the song.
        let style = house_style(lib, &input.library);
        let pb::element::Kind::Text(template) = convert::element(&Element::Text(style)) else { return Err(invalid()); };
        let actions: Vec<_> = scripture::house_start(lib, &input.library).iter()
            .map(|a| pb::Action { kind: Some(convert::action(a)) }).collect();
        for slide in input.groups.iter_mut().flat_map(|g| &mut g.slides) {
            // A preparation worker can return only text. Use the same local
            // canvas and box as ProposeSong and the temporary draft preview.
            slide.size = vec![1920.0, 1080.0];
            for element in &mut slide.elements {
                if let Some(pb::element::Kind::Text(text)) = &mut element.kind
                    && text.name != m::FIXED_TEMPLATE_TEXT
                {
                    let words = std::mem::take(&mut text.text);
                    text.clone_from(&template);
                    text.text = words;
                }
            }
            // Desktop never repeats a cue action on an automatic continuation.
            if slide.lyric_languages.as_ref().is_some_and(|p| !p.continuation_of.is_empty()) {
                slide.actions.clear();
            } else {
                slide.actions.clone_from(&actions);
            }
        }
        return Ok(());
    };
    let mut saved = convert::presentation(&entry.doc);
    if saved.library != input.library || saved.deck.is_some() || input.groups.len() > 120 {
        return Err(invalid());
    }
    merge_plan_pages(lib, &entry.doc, &mut saved, input, &edit.deleted_slide_ids)
        .ok_or_else(|| error(ErrorCode::Rejected, if edit.deleted_slide_ids.is_empty() {
            "This slide has booth settings or references. Merge it in myPresenter."
        } else {
            "This slide has booth settings or references. Remove it in myPresenter."
        }))?;
    if saved.groups.len() != input.groups.len()
        || saved.groups.iter().zip(&input.groups).any(|(old, new)| old.slides.len() != new.slides.len())
    {
        insert_plan_pages(&mut saved, input).ok_or_else(invalid)?;
    }
    saved.name = std::mem::take(&mut input.name);
    for (group, draft) in saved.groups.iter_mut().zip(&mut input.groups) {
        if group.id != draft.id || group.slides.len() != draft.slides.len() { return Err(invalid()); }
        group.name = std::mem::take(&mut draft.name);
        for (slide, page) in group.slides.iter_mut().zip(&mut draft.slides) {
            if slide.id != page.id { return Err(invalid()); }
            let paired = slide.lyric_languages.is_some();
            let words = |e: &pb::Element| matches!(&e.kind, Some(pb::element::Kind::Text(t))
                if t.name != m::FIXED_TEMPLATE_TEXT && (!paired || !t.text.trim().is_empty()));
            let mut edited = page.elements.iter_mut().filter(|e| words(e));
            for dest in slide.elements.iter_mut().filter(|e| words(e)) {
                let Some(pb::element::Kind::Text(target)) = &mut dest.kind else { return Err(invalid()); };
                let Some(pb::element::Kind::Text(source)) = &mut edited.next().ok_or_else(invalid)?.kind else { return Err(invalid()); };
                target.text = std::mem::take(&mut source.text);
            }
            if edited.next().is_some() { return Err(invalid()); }
            slide.lyric_languages = page.lyric_languages.take();
        }
    }
    *input = saved;
    Ok(())
}

/// A line that is only a label: "[Verse 1]", "Reff:", "REF.", "(Chorus 2x)", "Bait 2", "2.", "副歌：", or a label
/// with the first lyric line after a colon ("Reff: Kau baik"). Returns the group kind, its number, how
/// many times it plays, and the lyric text on the same line.
fn label(line: &str) -> Option<(&'static str, Option<u32>, u32, String)> {
    let (head, rest) = match line.split_once([':', '：']) {
        Some((h, r)) if !r.trim().is_empty() => (h, r.trim().to_owned()),
        _ => (line, String::new()),
    };
    let t = engine::sections::plain(head)
        .trim()
        .trim_matches(|c: char| "[]().:-*#".contains(c) || c.is_whitespace())
        .to_lowercase()
        .replace('×', "x");
    let mut times = 1;
    let mut words: Vec<&str> = t
        .split(|c: char| c.is_whitespace() || "()[].:".contains(c))
        .filter(|w| !w.is_empty())
        .collect();
    if let Some(n) = words
        .last()
        .and_then(|w| w.strip_suffix('x').or_else(|| w.strip_prefix('x')))
        .and_then(|n| n.parse().ok())
    {
        times = n;
        words.pop();
    }
    if let [word] = words.as_slice() {
        let end = word.find(|c: char| c.is_ascii_digit()).unwrap_or(word.len());
        let (short, suffix) = word.split_at(end);
        let short_kind = match short {
            "v" => Some("Verse"), "c" => Some("Chorus"), "pc" => Some("PreChorus"), "b" => Some("Bridge"), _ => None,
        };
        if let Some(k) = short_kind {
            if suffix.is_empty() { return Some((k, None, times.max(1), rest)); }
            if let Ok(number) = suffix.parse() { return Some((k, Some(number), times.max(1), rest)); }
        }
    }
    let number = |w: &str| w.parse::<u32>().ok();
    let joined: String = words
        .iter()
        .take_while(|w| number(w).is_none())
        .flat_map(|w| w.chars())
        .filter(|c| c.is_alphabetic())
        .collect();
    // A pasted "Reff2" must resolve the same repeat as "Reff 2". The
    // alphabetic key above intentionally leaves the numeric suffix out.
    let n = words.last().and_then(|w| {
        if joined.is_empty() { return number(w); }
        let prefix = w.trim_end_matches(|c: char| c.is_ascii_digit());
        number(&w[prefix.len()..])
    });
    let count = words.len();
    match (engine::sections::kind(&joined, n.is_some()), n) {
        (Some(k), n) if count <= 2 + usize::from(n.is_some()) => Some((k, n, times.max(1), rest)),
        // a hymn's verse number on a line of its own
        (None, Some(n)) if joined.is_empty() && count == 1 && rest.is_empty() => {
            Some(("Verse", Some(n), 1, rest))
        }
        _ => None,
    }
}

struct Block {
    label: Option<Label>,
    source_line: usize,
    heading: String,
    times: u32,
    lines: Vec<String>,
}

fn blocks(text: &str, keep_breaks: bool) -> Vec<Block> {
    let mut out: Vec<Block> = Vec::new();
    let mut open = false; // the last block still takes lines
    let mut gap = false;
    let mut filled: Vec<(&str, Option<u32>)> = Vec::new(); // labels that have lyrics already
    for (index, raw) in text.lines().enumerate() {
        let line = raw.trim();
        if line.is_empty() {
            if keep_breaks && out.last().is_some_and(|b| !b.lines.is_empty()) {
                gap = true;
                continue;
            }
            // "Reff:" with its lines after a blank line, unless it names a section given before (a repeat)
            open = matches!(out.last(), Some(b) if b.lines.is_empty() && b.label.is_some_and(|l| !filled.contains(&l)));
            continue;
        }
        if let Some((k, n, times, rest)) = label(line) {
            out.push(Block {
                label: Some((k, n)),
                source_line: index + 1,
                heading: line.to_owned(),
                times,
                lines: if rest.is_empty() { vec![] } else { vec![rest] },
            });
            open = true;
        } else if open && let Some(b) = out.last_mut() {
            if gap { b.lines.push(String::new()); }
            b.lines.push(line.to_owned());
        } else {
            out.push(Block {
                label: None,
                source_line: index + 1,
                heading: String::new(),
                times: 1,
                lines: vec![line.to_owned()],
            });
            open = true;
        }
        gap = false;
        if let Some(Block {
            label: Some(l),
            lines,
            ..
        }) = out.last()
            && !lines.is_empty()
            && !filled.contains(l)
        {
            filled.push(*l);
        }
    }
    out
}

fn same_text(lines: &[String]) -> String {
    lines
        .iter()
        .filter(|l| !l.is_empty())
        .map(|l| {
            l.split_whitespace()
                .collect::<Vec<_>>()
                .join(" ")
                .to_lowercase()
        })
        .collect::<Vec<_>>()
        .join("\n")
}

/// The groups (name and lines) in the order they first appear, and the order they play in.
#[cfg(test)]
fn sections(text: &str, keep_breaks: bool) -> Result<Sections, pb::SongSectionIssue> {
    sections_from_blocks(blocks(text, keep_breaks), false)
}

// Use only spacing and punctuation differences to match unlabeled lines. Keep the
// original wording of each distinct section and the number of times it was sung.
fn line_key(line: &str) -> String {
    line.chars().filter(|c| c.is_alphanumeric()).flat_map(char::to_lowercase).collect()
}

fn infer_blocks(lines: &[String]) -> Option<Vec<Block>> {
    if !(8..=256).contains(&lines.len()) {
        return None;
    }
    let keys: Vec<_> = lines.iter().map(|line| line_key(line)).collect();
    let mut repeats = HashMap::<(&str, &str), Vec<usize>>::new();
    for (index, pair) in keys.windows(2).enumerate() {
        if !pair[0].is_empty() && !pair[1].is_empty() && pair[0] != pair[1] {
            repeats.entry((&pair[0], &pair[1])).or_default().push(index);
        }
    }
    let run = |a: usize, b: usize, limit: usize| {
        keys[a..].iter().zip(&keys[b..]).take(limit.min(a.abs_diff(b)))
            .take_while(|(left, right)| left == right).count()
    };
    let (choruses, _) = repeats.values().filter_map(|starts| {
        let (&first, others) = starts.split_first()?;
        let length = others.iter().map(|&at| run(first, at, keys.len())).max()?;
        (first == 0 || first >= 2).then_some((starts, length))
    }).max_by_key(|(starts, length)| (starts.len(), *length, std::cmp::Reverse(starts[0])))?;
    let first = choruses[0];
    let verse_length = first;
    let verses: Vec<_> = if verse_length >= 2 {
        (0..keys.len()).filter(|&at| {
            keys.get(at..at + verse_length) == keys.get(..verse_length)
        }).collect()
    } else {
        Vec::new()
    };
    // Equal-length alternating passages provide no evidence as to which is the chorus.
    if verse_length >= 2 && choruses.len() <= verses.len() {
        return None;
    }
    let boundary = |at: usize| {
        choruses.iter().chain(&verses).copied().filter(|&next| next > at).min().unwrap_or(keys.len())
    };
    let chorus_length = choruses[1..].iter().map(|&at| {
        run(first, at, (boundary(first) - first).min(boundary(at) - at))
    }).max().filter(|&n| n >= 2)?;

    let mut result = Vec::new();
    let mut at = 0;
    let mut verse = 1;
    while at < lines.len() {
        let next = boundary(at);
        let (kind, number, end) = if verses.contains(&at) {
            ("Verse", Some(1), at + verse_length)
        } else if choruses.contains(&at) {
            let count = if at == first { chorus_length } else { run(first, at, chorus_length.min(next - at)) };
            ("Chorus", None, at + count)
        } else if next == keys.len() {
            ("Outro", None, next)
        } else if verses.len() >= 2 && choruses.contains(&next) {
            ("Bridge", None, next)
        } else {
            verse += 1;
            ("Verse", Some(verse), next)
        };
        result.push(Block {
            label: Some((kind, number)),
            source_line: at + 1,
            heading: String::new(),
            times: 1,
            lines: lines[at..end].to_vec(),
        });
        at = end;
    }
    Some(result)
}

fn sections_from_blocks(bs: Vec<Block>, inferred: bool) -> Result<Sections, pb::SongSectionIssue> {
    let key = |lines: &[String]| if inferred {
        lines.iter().map(|line| line_key(line)).collect::<Vec<_>>().join("\n")
    } else {
        same_text(lines)
    };
    // Without a Chorus label, the block that comes back most often is the chorus (verses may repeat too).
    let mut seen: Vec<(String, usize)> = Vec::new();
    for b in bs.iter().filter(|b| b.label.is_none() && !b.lines.is_empty()) {
        let t = key(&b.lines);
        match seen.iter_mut().find(|(s, _)| *s == t) {
            Some((_, n)) => *n += 1,
            None => seen.push((t, 1)),
        }
    }
    let labelled = bs.iter().any(|b| matches!(b.label, Some(("Chorus", _))));
    let most = seen.iter().map(|(_, n)| *n).max().unwrap_or(0);
    let mut repeats = seen.iter().filter(|(_, n)| *n == most && most > 1 && !labelled);
    let chorus = repeats.next().filter(|_| repeats.next().is_none()).map(|(t, _)| t.clone());
    let mut groups: Vec<(String, Vec<String>)> = Vec::new();
    let mut by_text: HashMap<String, usize> = HashMap::new();
    // A paste may number occurrences (Chorus 1, Chorus 2) even when
    // the entire part is identical. Keep each heading as a valid repeat
    // reference, but give identical words of the same kind one group ID.
    let mut labels = Vec::<Vec<Label>>::new();
    let mut positions = Vec::new();
    let mut verses = 0u32;
    let mut unnamed = 0;
    let name_for = |groups: &[(String, Vec<String>)], base: &str, n: Option<u32>| -> String {
        let want = match n {
            Some(n) => format!("{base} {n}"),
            None => base.to_owned(),
        };
        if !groups.iter().any(|(g, _)| *g == want) {
            return want;
        }
        (2..)
            .map(|i| format!("{base} {i}"))
            .find(|w| !groups.iter().any(|(g, _)| g == w))
            .expect("a free name")
    };
    for b in &bs {
        if b.times > 100 {
            return Err(pb::SongSectionIssue { line: b.source_line as u32, heading: b.heading.clone(), too_many_repeats: true, ..Default::default() });
        }
        let text = key(&b.lines);
        let at = if b.lines.is_empty() {
            None // resolve the repeat after all the lyrics are known
        } else if let Some(i) = match b.label {
            Some(label) => labels.iter().enumerate().position(|(i, names)| {
                (names.contains(&label) && key(&groups[i].1) == text)
                    || (names.iter().any(|n| n.0 == label.0) && groups[i].1 == b.lines)
            }),
            None => by_text.get(&text).copied(),
        } {
            if let Some(label) = b.label && !labels[i].contains(&label) { labels[i].push(label); }
            Some(i)
        } else {
            let name = match b.label {
                Some(("Verse", n)) => {
                    verses = n.unwrap_or_else(|| verses.saturating_add(1));
                    name_for(&groups, "Verse", Some(verses))
                }
                Some((k, n)) => name_for(&groups, k, n),
                None if chorus.as_ref() == Some(&text) => {
                    name_for(&groups, "Chorus", None)
                }
                None if seen.iter().any(|(s, n)| *s == text && *n > 1) => {
                    unnamed += 1;
                    name_for(&groups, "Section", Some(unnamed))
                }
                None => {
                    verses = verses.saturating_add(1);
                    name_for(&groups, "Verse", Some(verses))
                }
            };
            groups.push((name, b.lines.clone()));
            by_text.entry(text).or_insert(groups.len() - 1);
            labels.push(b.label.into_iter().collect());
            Some(groups.len() - 1)
        };
        positions.push((b, at));
    }
    let mut order = Vec::new();
    for (b, at) in positions {
        let index = if let Some(i) = at {
            i
        } else {
            let Some((base, number)) = b.label else { continue; };
            let mut candidates: Vec<usize> = labels.iter().enumerate().filter_map(|(i, names)| {
                names.iter().any(|&(k, n)| k == base && (number.is_none() || n == number)).then_some(i)
            }).collect();
            if candidates.is_empty() && let Some(n) = number {
                let named = format!("{base} {n}");
                candidates.extend(groups.iter().position(|(name, _)| *name == named || (n == 1 && name == base)));
            }
            match candidates.as_slice() {
                [i] => *i,
                [] if matches!(base, "Intro" | "Interlude" | "Outro") => continue,
                _ => return Err(pb::SongSectionIssue {
                    line: b.source_line as u32,
                    heading: b.heading.clone(),
                    ambiguous: !candidates.is_empty(),
                    times: b.times,
                    choices: candidates.into_iter().filter_map(|i| {
                        let (name, lines) = &groups[i];
                        let reference = if name == base { format!("{base} 1") } else { name.clone() };
                        let (_, number, ..) = label(&reference)?;
                        let explicit: Vec<_> = labels.iter().enumerate().filter_map(|(j, names)|
                            names.contains(&(base, number)).then_some(j)).collect();
                        if !explicit.is_empty() && explicit != [i] { return None; }
                        Some(pb::SongSectionChoice { reference, first_line: lines.first().cloned().unwrap_or_default() })
                    }).collect(),
                    ..Default::default()
                }),
            }
        };
        order.extend(std::iter::repeat_n(index, b.times as usize));
    }
    Ok((groups, order))
}

/// The colour the library's songs use most for a group name ("Verse 2"), else for its kind ("Verse").
fn colours(lib: &Library) -> impl Fn(&str) -> Option<[f32; 4]> {
    let mut counts: HashMap<String, HashMap<[u32; 4], usize>> = HashMap::new();
    for e in lib.presentations().filter(|e| e.doc.library == "Song") {
        for g in &e.doc.groups {
            if let Some(c) = g.color {
                let key = c.map(f32::to_bits);
                for name in [
                    g.name.clone(),
                    g.name.split(' ').next().unwrap_or_default().to_owned(),
                ] {
                    *counts.entry(name).or_default().entry(key).or_default() += 1;
                }
            }
        }
    }
    let best: HashMap<String, [f32; 4]> = counts
        .into_iter()
        .filter_map(|(n, c)| {
            c.into_iter()
                .max_by_key(|(_, k)| *k)
                .map(|(c, _)| (n, c.map(f32::from_bits)))
        })
        .collect();
    move |name: &str| {
        best.get(name)
            .or_else(|| best.get(name.split(' ').next().unwrap_or_default()))
            .copied()
    }
}

/// The first text box of `library`'s presentations: what MakeScripture does for Ayat.
fn house_style(lib: &Library, library: &str) -> m::TextBox {
    style(lib, library).or_else(|| style(lib, "Song")).unwrap_or_else(scripture::default_style)
}

fn style(lib: &Library, library: &str) -> Option<m::TextBox> {
    lib.presentations()
        .filter(|e| e.doc.library == library)
        .flat_map(|e| {
            e.doc
                .groups
                .iter()
                .flat_map(|g| g.slides.iter())
                .flat_map(|s| s.elements.iter())
        })
        .find_map(|e| match e {
            Element::Text(t) if !t.text.trim().is_empty() && t.name != m::FIXED_TEMPLATE_TEXT
                && t.rect[2] > 0.0 && t.rect[3] > 0.0 && t.size > 0.0 && t.color[3] > 0.0 => Some(t.clone()),
            _ => None,
        })
}

/// The first lyric line, as the song's name when none is given.
fn first_line(doc: &m::Presentation) -> String {
    let text = doc
        .groups
        .iter()
        .flat_map(|g| g.slides.iter())
        .flat_map(|s| s.elements.iter())
        .find_map(|e| {
            if let Element::Text(t) = e {
                Some(t.text.as_str())
            } else {
                None
            }
        });
    text.and_then(|t| t.lines().next())
        .unwrap_or_default()
        .trim()
        .trim_end_matches([',', '.', ';', ':'])
        .to_owned()
}

fn lyric_words(doc: &m::Presentation) -> String {
    doc.slides_in_order().into_iter()
        .filter(|slide| slide.enabled)
        .flat_map(|slide| slide.elements.iter())
        .filter_map(|element| match element {
            Element::Text(text) => Some(text.text.as_str()),
            _ => None,
        })
        .flat_map(str::split_whitespace)
        .map(str::to_lowercase)
        .collect::<Vec<_>>()
        .join(" ")
}

fn exact_song<'a>(lib: &'a Library, draft: &m::Presentation, title: &str) -> Option<&'a m::Presentation> {
    let words = lyric_words(draft);
    if words.is_empty() { return None; }
    let mut matches = lib.presentations().map(|entry| entry.doc.as_ref()).filter(|song| {
        song.library == draft.library
            && (title.is_empty() || song.name.trim().eq_ignore_ascii_case(title))
            && lyric_words(song) == words
    });
    matches.next().filter(|_| matches.next().is_none())
}

fn group_words(group: &m::Group) -> String {
    group.slides.iter().filter(|slide| slide.enabled).flat_map(|slide| &slide.elements)
        .filter_map(|element| match element { Element::Text(text) => Some(text.text.as_str()), _ => None })
        .flat_map(str::split_whitespace).map(str::to_lowercase).collect::<Vec<_>>().join(" ")
}

/// Reuse the saved words and styles when the same sections occur in a different order this week.
fn reordered_song<'a>(lib: &'a Library, draft: &m::Presentation, title: &str) -> Option<(&'a m::Presentation, Vec<String>)> {
    let groups: Vec<_> = draft.groups.iter().map(group_words).collect();
    if groups.len() < 2 || groups.iter().any(String::is_empty) { return None; }
    let mut matches = lib.presentations().filter_map(|entry| {
        let song = entry.doc.as_ref();
        if song.library != draft.library || song.groups.len() != groups.len()
            || !title.is_empty() && !song.name.trim().eq_ignore_ascii_case(title) { return None; }
        let words: Vec<_> = song.groups.iter().map(group_words).collect();
        let mut mapping = HashMap::new();
        let mut used = std::collections::HashSet::new();
        for (group, text) in draft.groups.iter().zip(&groups) {
            let mut options = words.iter().enumerate().filter(|(_, candidate)| *candidate == text);
            let (index, _) = options.next()?;
            if options.next().is_some() || !used.insert(index) { return None; }
            mapping.insert(group.id.as_str(), song.groups[index].id.clone());
        }
        let mut ids = draft.groups.iter().map(|group| group.id.as_str()).collect::<Vec<_>>();
        if let Some(order) = draft.arrangements.iter().find(|a| Some(&a.id) == draft.selected_arrangement.as_ref()) {
            ids = order.groups.iter().map(String::as_str).collect();
        }
        Some((song, ids.into_iter().map(|id| mapping[id].clone()).collect()))
    });
    matches.next().filter(|_| matches.next().is_none())
}

/// The song `p` asks for, before the spelling net.
fn make(lib: &Library, p: &pb::ProposeSong, (groups, order): Sections) -> Result<m::Presentation, pb::Error> {
    if groups.is_empty() {
        return Err(error(ErrorCode::BadRequest, "no lyrics in the pasted text"));
    }
    let library = if p.library.trim() == "SING" { "SING" } else { "Song" };
    let style = house_style(lib, library);
    // the look and stage layouts the library's songs start with, on every slide, as most of the church's song slides carry them
    let actions = scripture::house_start(lib, library);
    let colour = colours(lib);
    let per = if p.lines_per_slide == 0 {
        2
    } else {
        p.lines_per_slide as usize
    };
    let groups: Vec<m::Group> = groups
        .iter()
        .map(|(name, lines)| m::Group {
            id: crate::new_id(),
            name: name.clone(),
            color: colour(name),
            slides: lines.split(|l| l.is_empty())
                .filter(|lines| !lines.is_empty())
                .flat_map(|lines| lines.chunks(per))
                .map(|chunk| m::Slide {
                    id: crate::new_id(),
                    enabled: true,
                    size: [1920.0, 1080.0],
                    elements: vec![Element::Text(m::TextBox {
                        text: chunk.join("\n"),
                        ..style.clone()
                    })],
                    actions: actions.clone(),
                    ..Default::default()
                })
                .collect(),
        })
        .collect();
    let once: Vec<usize> = (0..groups.len()).collect();
    let arrangement = (order != once).then(|| m::Arrangement {
        id: crate::new_id(),
        name: "Master".into(),
        groups: order.iter().map(|&i| groups[i].id.clone()).collect(),
    });
    let mut doc = m::Presentation {
        id: crate::new_id(),
        name: p.name.trim().to_owned(),
        library: library.to_owned(),
        selected_arrangement: arrangement.as_ref().map(|a| a.id.clone()),
        arrangements: arrangement.into_iter().collect(),
        groups,
        ..Default::default()
    };
    if doc.name.is_empty() {
        doc.name = first_line(&doc);
    }
    Ok(doc)
}

/// The programs on this computer that have songs, and what each would add to this library.
pub fn sources(lib: &Library) -> Vec<pb::SongSource> {
    engine::import::songs::installed().into_iter().filter_map(|(program, path)| {
        let path = path.to_string_lossy().into_owned();
        let (songs, report) = import(lib, std::slice::from_ref(&path));
        let titles = songs.iter().filter_map(|s| s.presentation.as_ref()).map(|p| p.name.clone()).take(3).collect();
        (songs.len() + report.already as usize > 0)
            .then(|| pb::SongSource { program: program.into(), path, songs: songs.len() as u32, titles })
    }).collect()
}

/// The songs in these files that the library does not have yet, in its house style, and what was left out.
pub fn import(lib: &Library, paths: &[String]) -> (Vec<pb::SongProposal>, pb::ImportReport) {
    let paths: Vec<_> = paths.iter().map(std::path::PathBuf::from).collect();
    let mut known: std::collections::HashSet<String> = lib.presentations()
        .filter(|e| matches!(e.doc.library.as_str(), "Song" | "SING")).map(|e| lyric_words(&e.doc)).collect();
    let mut report = pb::ImportReport::default();
    let mut songs = Vec::new();
    for file in engine::import::songs::find(&paths) {
        let read = match engine::import::songs::read(&file) {
            Ok(read) => read,
            Err(_) => {
                report.skipped += 1;
                if report.unread.len() < 20 { report.unread.push(file.file_name().unwrap_or_default().to_string_lossy().into_owned()); }
                continue;
            }
        };
        for song in read {
            let groups = song.sections.into_iter().map(|s| (s.name, s.slides.join(&String::new()))).collect();
            // One line on each slide for the measured fit, which joins them again
            let request = pb::ProposeSong {
                name: song.title, lines_per_slide: if song.authored { u32::MAX } else { 1 }, ..Default::default()
            };
            let Ok(mut doc) = make(lib, &request, (groups, song.order)) else { continue };
            doc.ccli_song_number = song.ccli;
            let words = lyric_words(&doc);
            if words.is_empty() { continue; }
            if !known.insert(words) { report.already += 1; continue; }
            songs.push(pb::SongProposal {
                presentation: Some(convert::presentation(&doc)), authored_breaks: song.authored, ..Default::default()
            });
        }
    }
    (songs, report)
}

/// The proposal with the spelling net's corrections applied and listed.
pub fn propose(
    lib: &Library,
    net: Option<&engine::spelling::net::Net>,
    bibles: &[&engine::bible::Bible],
    p: &pb::ProposeSong,
) -> Result<pb::response::Result, pb::Error> {
    // Keep each authored line available to the booth's measured reflow. Spelling is applied before
    // the fit is decided, so a change in the spelling can change the slide break.
    let mut draft = p.clone();
    if draft.auto_reflow {
        draft.lines_per_slide = 1;
    }
    if let Some((head, title)) = draft.text.lines().find(|line| !line.trim().is_empty()).and_then(|line| line.split_once(':'))
        && matches!(head.trim().to_ascii_lowercase().as_str(), "judul" | "title") && !title.trim().is_empty()
    {
        if draft.name.trim().is_empty() { draft.name = title.trim().to_owned(); }
        if let Some(start) = draft.text.find(head) {
            let end = draft.text[start..].find('\n').map_or(draft.text.len(), |i| start + i);
            draft.text.replace_range(start..end, "");
        }
    }
    let has_headings = draft.text.lines().filter(|l| label(l).is_some()).take(2).count() == 2;
    let authored_breaks = p.check_references && has_headings && blocks(&draft.text, true)
        .iter().any(|block| block.lines.iter().any(String::is_empty));
    if authored_breaks { draft.lines_per_slide = u32::MAX; }
    let blocks = blocks(&draft.text, authored_breaks);
    let inferred = if draft.auto_reflow {
        match blocks.as_slice() {
            [block] if block.label.is_none() => infer_blocks(&block.lines),
            _ => None,
        }
    } else { None };
    let sections = match inferred.map_or_else(
        || sections_from_blocks(blocks, false),
        |blocks| sections_from_blocks(blocks, true),
    ) {
        Ok(sections) => sections,
        Err(issue) if p.report_section_issues => return Ok(pb::response::Result::SongProposal(pb::SongProposal {
            section_issue: Some(issue),
            ..Default::default()
        })),
        Err(issue) => return Err(error(ErrorCode::BadRequest, format!("Check the section repeat on line {}.", issue.line))),
    };
    let mut doc = make(lib, &draft, sections)?;
    let corrections = net
        .filter(|_| !p.review_only && !authored_breaks)
        .map(|net| engine::spelling::net::correct_presentation(net, &mut doc, bibles))
        .unwrap_or_default();
    if draft.name.trim().is_empty() {
        doc.name = first_line(&doc); // as corrected
    }
    if p.auto_reflow && let Some(saved) = exact_song(lib, &doc, draft.name.trim()) {
        return Ok(pb::response::Result::SongProposal(pb::SongProposal {
            presentation: Some(convert::presentation(saved)),
            ..Default::default()
        }));
    }
    if p.auto_reflow && p.reuse_with_item_order && let Some((saved, order)) = reordered_song(lib, &doc, draft.name.trim()) {
        return Ok(pb::response::Result::SongProposal(pb::SongProposal {
            presentation: Some(convert::presentation(saved)), item_group_order: order, ..Default::default()
        }));
    }
    Ok(pb::response::Result::SongProposal(pb::SongProposal {
        presentation: Some(convert::presentation(&doc)),
        corrections: corrections.iter().map(convert::correction).collect(),
        authored_breaks,
        ..Default::default()
    }))
}

/// Only settled readings are applied to a first draft. The same review can
/// still carry uncertain wording for the operator to decide in place.
pub fn apply_reference_review(
    song: &mut pb::SongProposal,
    mut review: pb::LyricReview,
    net: &engine::spelling::net::Net,
) {
    use engine::spelling::{Context, Kind, apply, net::accept};
    let Some(presentation) = &mut song.presentation else { return; };
    let mut doc = convert::presentation_back(presentation);
    doc.spelling.next_id = song.corrections.iter().map(|c| c.id).max().unwrap_or(0);
    review.suggestions.sort_by_key(|c| std::cmp::Reverse(c.at));
    let mut pending: Vec<pb::Correction> = Vec::new();
    for mut item in std::mem::take(&mut review.suggestions) {
        if item.rule != "reference" || item.decided_by.is_empty() {
            pending.push(item);
            continue;
        }
        let house_spelling = net.house.findings(&item.after, Kind::Lyric, &Context::default())
            .into_iter().filter(|change| matches!(change.rule.as_str(), "phrase.lyric_spelling" | "god.separated")
                || change.rule.starts_with("punct.lyric_"))
            .collect::<Vec<_>>();
        item.after = apply(&item.after, &house_spelling);
        if item.before == item.after { continue; }
        let Ok(mut applied) = accept(&mut doc, &convert::correction_back(&item)) else { continue; };
        let delta = applied.after.len() as i64 - applied.before.len() as i64;
        for other in pending.iter_mut().chain(&mut song.corrections) {
            if other.slide_id == item.slide_id && other.element == item.element && other.at > item.at {
                other.at = (i64::from(other.at) + delta) as u32;
            }
        }
        applied.auto = true;
        song.corrections.push(convert::correction(&applied));
    }
    pending.reverse();
    review.suggestions = pending;
    *presentation = convert::presentation(&doc);
    song.review = Some(review);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn songs_from_other_programs_come_in_once() {
        let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../engine/tests/data/songs");
        let empty = Library::from_model(&m::Library::default());
        let (songs, report) = import(&empty, &[data.to_string_lossy().into_owned()]);
        assert!(!songs.is_empty() && report.skipped == 0, "{report:?}");
        let first = songs[0].presentation.as_ref().unwrap();
        assert!(first.library == "Song" && !first.groups.is_empty() && first.groups.iter().all(|g| !g.slides.is_empty()));
        // Everything is there already, also when the title is different
        let known = m::Library {
            presentations: songs.iter().map(|s| m::Presentation {
                name: "Another title".into(), ..convert::presentation_back(s.presentation.as_ref().unwrap())
            }).collect(),
            ..Default::default()
        };
        let (again, report) = import(&Library::from_model(&known), &[data.to_string_lossy().into_owned()]);
        assert!(again.is_empty() && report.already > 0, "{report:?}");
        let (none, report) = import(&empty, &[data.join("missing.xml").to_string_lossy().into_owned()]);
        assert_eq!((none.len(), report.skipped, report.unread), (0, 1, vec!["missing.xml".to_owned()]));
    }

    #[test]
    fn plan_lyrics_change_only_words_and_use_local_layouts_when_created() {
        use pb::presentation_op::Op;
        let mut saved: pb::Presentation = serde_json::from_str(include_str!("../../contracts/myplan/lyrics.json")).unwrap();
        let first = &mut saved.groups[0].slides[0];
        first.actions.push(pb::Action { kind: Some(pb::action::Kind::AudienceLook("House".into())) });
        first.actions.push(pb::Action { kind: Some(pb::action::Kind::Timer("Local".into())) });
        first.elements.push(pb::Element { kind: Some(pb::element::Kind::Image(Default::default())) });
        let model = convert::presentation_back(&saved);
        let mut expected = convert::presentation(&model);
        let mut lib = Library::from_model(&m::Library { presentations: vec![model], ..Default::default() });
        let mut draft = saved.clone();
        let first = &mut draft.groups[0].slides[0];
        first.actions.clear();
        first.notes.clear();
        first.elements = vec![pb::Element { kind: Some(pb::element::Kind::Text(pb::TextBox {
            text: "Pagi cerah".into(), ..Default::default()
        })) }];
        let mut edit = pb::EditPresentation {
            id: saved.id.clone(), base_revision: lib.presentation(&saved.id).unwrap().revision,
            ops: vec![pb::PresentationOp { op: Some(Op::Replace(draft)) }], ..Default::default()
        };
        let mut stale = edit.clone();
        stale.base_revision += 1;
        assert_eq!(plan_edit(&lib, &mut stale).unwrap_err().code, ErrorCode::StaleRevision as i32);
        plan_edit(&lib, &mut edit).unwrap();
        let Some(pb::element::Kind::Text(text)) = &mut expected.groups[0].slides[0].elements[1].kind else { panic!() };
        text.text = "Pagi cerah".into();
        assert_eq!(edit.ops[0].op, Some(Op::Replace(expected)));
        lib.apply_presentation(&edit).unwrap();
        edit.id = "new".into();
        edit.base_revision = 0;
        let Some(Op::Replace(new)) = &mut edit.ops[0].op else { panic!() };
        new.id.clone_from(&edit.id);
        plan_edit(&lib, &mut edit).unwrap();
        let Some(Op::Replace(new)) = &edit.ops[0].op else { panic!() };
        for slide in new.groups.iter().flat_map(|g| &g.slides) {
            assert_eq!(slide.size, [1920.0, 1080.0]);
            for text in slide.elements.iter().filter_map(|e| match &e.kind {
                Some(pb::element::Kind::Text(t)) if t.name != m::FIXED_TEMPLATE_TEXT => Some(t),
                _ => None,
            }) {
                assert!(text.rect[2] > 0.0 && text.rect[3] > 0.0 && text.size > 0.0 && text.color[3] > 0.0);
            }
            if slide.id == "v2" {
                assert!(slide.actions.is_empty());
            } else {
                assert_eq!(slide.actions, saved.groups[0].slides[0].actions[..1]);
            }
        }
    }

    #[test]
    fn plan_merges_plain_lyrics_and_preserves_every_other_cue() {
        use pb::{element::Kind::Text, presentation_op::Op};
        let page = |id: &str, words: &str| pb::Slide {
            id: id.into(), enabled: true, elements: vec![pb::Element { kind: Some(Text(pb::TextBox {
                text: words.into(), ..Default::default()
            })) }], ..Default::default()
        };
        let mut first = page("one", "A\nB");
        first.notes = "Operator".into();
        first.actions.push(pb::Action { kind: Some(pb::action::Kind::Timer("Start".into())) });
        let second = page("two", "C\nD");
        let blank = pb::Slide { id: "black".into(), ..Default::default() };
        let old = pb::Presentation { id: "song".into(), library: "Song".into(), name: "Song".into(),
            groups: vec![pb::Group { id: "v".into(), slides: vec![first, second, blank], ..Default::default() }],
            ..Default::default() };
        let mut next = old.clone();
        next.groups[0].slides.splice(0..2, [page("one", "A\nB\nC\nD")]);
        let run = |source: &pb::Presentation, input: &pb::Presentation, plans: Vec<m::Rundown>| {
            let model = convert::presentation_back(source);
            let lib = Library::from_model(&m::Library { presentations: vec![model], rundowns: plans, ..Default::default() });
            let mut edit = pb::EditPresentation { id:"song".into(), base_revision: 1,
                ops: vec![pb::PresentationOp { op: Some(Op::Replace(input.clone())) }], ..Default::default() };
            plan_edit(&lib, &mut edit)?;
            let Some(Op::Replace(result)) = edit.ops.remove(0).op else { panic!() };
            Ok::<_,pb::Error>(result)
        };
        let merged = run(&old, &next, vec![]).unwrap();
        assert_eq!(merged.groups[0].slides.len(), 2);
        assert_eq!(merged.groups[0].slides[0].notes, "Operator");
        assert_eq!(merged.groups[0].slides[0].actions, old.groups[0].slides[0].actions);
        assert_eq!(merged.groups[0].slides[1].id, "black");
        let mut drop = old.clone();
        drop.groups[0].slides.remove(1);
        assert!(run(&old, &drop, vec![]).is_err());
        drop.groups[0].slides.pop();
        assert!(run(&old, &drop, vec![]).is_err());
        let mut protected = old.clone();
        protected.groups[0].slides[1].actions = old.groups[0].slides[0].actions.clone();
        assert!(run(&protected, &next, vec![]).is_err());
        protected.groups[0].slides[1].actions.clear();
        protected.groups[0].slides[1].notes = "Do not drop".into();
        assert!(run(&protected, &next, vec![]).is_err());
        let mut plan = m::Rundown::default();
        plan.progress.resume = Some(m::ResumePoint { presentation_id: "song".into(), slide_id: "two".into(),
            content: 0, segment_id: String::new(), revision: 1, index: 1, occurrence: 0, confirmed_ms: 0, preset: String::new(), hidden: vec![] });
        assert!(run(&old, &next, vec![plan]).is_err());
        let mut split = old.clone();
        split.groups[0].slides.splice(0..1, [page("one","A"), page("added","B")]);
        let result = run(&old, &split, vec![]).unwrap();
        let slides = &result.groups[0].slides;
        assert_eq!(slides.iter().map(|s| s.id.as_str()).collect::<Vec<_>>(), ["one","added","two","black"]);
        assert!(slides[1].actions.is_empty());
        assert_eq!(slides[2], convert::presentation(&convert::presentation_back(&old)).groups[0].slides[1]);
    }

    #[test]
    fn plan_deletes_only_declared_plain_cues_and_keeps_a_lyric_in_the_part() {
        use pb::{element::Kind::Text, presentation_op::Op};
        let page = |key: &str| pb::Slide { id:key.into(), enabled:true,
            elements: vec![pb::Element { kind:Some(Text(pb::TextBox { text:key.into(), ..Default::default() })) }],
            ..Default::default() };
        let original = pb::Presentation { id:"song".into(), name:"Song".into(), library:"Song".into(),
            groups: vec![pb::Group { id:"verse".into(), slides:vec![page("one"), page("two"), page("three")], ..Default::default() }],
            ..Default::default() };
        let run = |first: pb::Slide, ids: &[&str], remaining: Vec<pb::Slide>| {
            let mut source = original.clone();
            source.groups[0].slides[0] = first;
            let lib = Library::from_model(&m::Library { presentations:vec![convert::presentation_back(&source)], ..Default::default() });
            let mut input = original.clone();
            input.groups[0].slides = remaining;
            let mut edit = pb::EditPresentation { id:"song".into(), base_revision:1,
                deleted_slide_ids:ids.iter().map(|s| (*s).to_owned()).collect(),
                ops:vec![pb::PresentationOp { op:Some(Op::Replace(input)) }], ..Default::default() };
            plan_edit(&lib, &mut edit)
        };
        let first = page("one");
        let keep = vec![page("two"),page("three")];
        run(first.clone(), &["one"], keep.clone()).unwrap();
        run(first.clone(), &["one","three"], vec![page("two")]).unwrap();
        for declaration in [&[][..], &["two"], &["one","one"], &["one","unknown"]] {
            assert!(run(first.clone(), declaration, keep.clone()).is_err());
        }
        assert!(run(first.clone(), &["one","two","three"], vec![]).is_err());
        for protected in [
            pb::Slide { notes:"Do not lose".into(), ..first.clone() },
            pb::Slide { actions:vec![pb::Action { kind:Some(pb::action::Kind::Timer("Start".into())) }], ..first.clone() },
            pb::Slide { elements:vec![], ..first.clone() },
            pb::Slide { lyric_languages:Some(pb::LyricLanguages { source:"id".into(), ..Default::default() }), ..first.clone() },
            pb::Slide { background:vec![0.1,0.2,0.3,1.0], ..first.clone() },
        ] {
            assert!(run(protected, &["one"], keep.clone()).is_err());
        }
    }

    #[test]
    fn plan_inserts_slides_and_sections_without_moving_or_copying_operator_cues() {
        use pb::presentation_op::Op;
        use pb::element::Kind::Text;
        let mut original: pb::Presentation = serde_json::from_str(include_str!("../../contracts/myplan/lyrics.json")).unwrap();
        let first = &mut original.groups[0].slides[0];
        first.notes = "booth".into();
        first.actions = vec![pb::Action { kind: Some(pb::action::Kind::Timer("Booth".into())) },
            pb::Action { kind: Some(pb::action::Kind::AudienceLook("Local".into())) }];
        let model = convert::presentation_back(&original);
        let saved = convert::presentation(&model);
        let mut lib = Library::from_model(&m::Library { presentations: vec![model], ..Default::default() });
        let mut draft = saved.clone();
        let mut page = draft.groups[0].slides[0].clone();
        page.elements.retain(|e| matches!(&e.kind,Some(Text(t)) if !t.text.is_empty() && t.name != m::FIXED_TEMPLATE_TEXT));
        page.id = "added".into();
        page.notes = "must not pass".into();
        page.actions = vec![pb::Action { kind: Some(pb::action::Kind::Timer("No".into())) }];
        draft.groups[0].slides.push(page.clone());
        page.id = "pc1".into();
        draft.groups.insert(1, pb::Group {id:"pc".into(), name:"Pre-Chorus".into(), slides:vec![page], ..Default::default()});
        let mut invalid = draft.clone();
        invalid.groups[0].slides.remove(0);
        assert!(insert_plan_pages(&mut saved.clone(), &invalid).is_none());
        let mut second_verse = draft.clone();
        second_verse.groups[1].name = "Verse 2".into();
        second_verse.groups[1].color = vec![1.0; 4];
        let mut styled = saved.clone();
        insert_plan_pages(&mut styled, &second_verse).unwrap();
        assert_eq!(styled.groups[1].color, saved.groups[0].color);
        assert_eq!(styled.groups[1].slides[0].elements[1], saved.groups[0].slides[0].elements[1]);
        assert_eq!(styled.groups[0].slides[2].elements, saved.groups[0].slides[1].elements);
        invalid = draft.clone();
        invalid.groups[1].slides[0].id = "added".into();
        assert!(insert_plan_pages(&mut saved.clone(), &invalid).is_none());
        let mut edit = pb::EditPresentation {
            id: saved.id.clone(), base_revision: lib.presentation(&saved.id).unwrap().revision,
            ops: vec![pb::PresentationOp { op: Some(Op::Replace(draft)) }], ..Default::default()
        };
        plan_edit(&lib, &mut edit).unwrap();
        let Some(Op::Replace(next)) = &edit.ops[0].op else { panic!() };
        assert_eq!(next.groups[0].slides[0], saved.groups[0].slides[0]);
        assert_eq!(next.groups[2], saved.groups[1]);
        let new = &next.groups[1].slides[0];
        assert_eq!(new.actions, saved.groups[0].slides[0].actions[1..]);
        assert!(new.notes.is_empty() && new.completion.is_none() && new.enabled);
        assert_eq!(new.lyric_languages, saved.groups[0].slides[0].lyric_languages);
        let order = &next.arrangements.iter().find(|a| Some(&a.id) == next.selected_arrangement.as_ref()).unwrap().groups;
        assert_eq!(order, &["v", "c", "v", "pc"]);
        lib.apply_presentation(&edit).unwrap();
    }

    #[test]
    fn pasted_lyrics_cannot_be_registered_as_a_speaker_deck() {
        let request = pb::ProposeSong { library: "PPT".into(), text: "Hope and love".into(), ..Default::default() };
        let pb::response::Result::SongProposal(proposal) = propose(&Library::default(), None, &[], &request).unwrap() else {
            panic!("expected a song");
        };
        assert_eq!(proposal.presentation.unwrap().library, "Song");
    }

    #[test]
    fn plain_paste_retains_a_short_chorus_and_the_performance_order() {
        let verse = ["An opening line", "A second opening line", "The next opening line", "The end of the verse"];
        let chorus = ["All voices sing", "Each voice answers", "The chorus continues", "We sing together", "A closing phrase"];
        let bridge = ["Here is a new thought", "It changes the tone", "A moment to reflect", "The song builds again"];
        let outro = ["Oh oh", "A closing phrase"];
        let lines = [verse.as_slice(), &chorus, &verse, &chorus, &bridge, &chorus[..4], &chorus, &outro].concat();
        let request = pb::ProposeSong { name: "A song".into(), text: lines.join("\n"), auto_reflow: true, ..Default::default() };
        let pb::response::Result::SongProposal(proposal) = propose(&Library::default(), None, &[], &request).unwrap() else {
            panic!("expected a song");
        };
        let doc = convert::presentation_back(&proposal.presentation.unwrap());
        let sequence: Vec<_> = doc.arrangements[0].groups.iter().map(|id| doc.groups.iter().find(|g| &g.id == id).unwrap().name.as_str()).collect();
        assert_eq!(sequence, ["Verse 1", "Chorus", "Verse 1", "Chorus", "Bridge", "Chorus 2", "Chorus", "Outro"]);
        let lyrics: Vec<_> = doc.slides_in_order().iter().map(|slide| {
            let [Element::Text(text)] = slide.elements.as_slice() else { panic!("expected text"); };
            text.text.clone()
        }).collect();
        assert_eq!(lyrics, lines);
    }

    #[test]
    fn initial_review_applies_settled_reference_readings_and_reanchors_suggestions() {
        let library = Library::default();
        let house = engine::spelling::House::load(&std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../data")).unwrap();
        let net = engine::spelling::net::Net::new(house, &m::Library::default());
        let lyrics = "Ku menata hati dan ingin bersyukur";
        let request = pb::ProposeSong { name: "Example".into(), text: lyrics.into(), ..Default::default() };
        let pb::response::Result::SongProposal(mut song) = propose(&library, None, &[], &request).unwrap() else {
            panic!("expected a song");
        };
        let slide_id = song.presentation.as_ref().unwrap().groups[0].slides[0].id.clone();
        let review = pb::LyricReview { suggestions: vec![
            pb::Correction { slide_id: slide_id.clone(), at: lyrics.find("hati").unwrap() as u32,
                before: "hati".into(), after: "hati-Mu".into(), rule: "reference".into(),
                decided_by: "https://example.com/lyrics".into(), ..Default::default() },
            pb::Correction { slide_id, at: lyrics.find("ingin").unwrap() as u32,
                before: "ingin".into(), after: "mau".into(), rule: "realword.library".into(),
                ..Default::default() },
        ], ..Default::default() };
        apply_reference_review(&mut song, review, &net);
        let doc = convert::presentation_back(song.presentation.as_ref().unwrap());
        let [Element::Text(text)] = doc.groups[0].slides[0].elements.as_slice() else { panic!("expected text"); };
        assert_eq!(text.text, "Ku menata hati-Mu dan ingin bersyukur");
        assert_eq!(song.corrections.len(), 1);
        assert!(song.corrections[0].auto);
        let suggestions = song.review.unwrap().suggestions;
        assert_eq!(suggestions.len(), 1);
        assert_eq!(suggestions[0].at as usize, text.text.find("ingin").unwrap());
    }

    #[test]
    fn reuses_a_unique_exact_song_but_keeps_other_repetitions_separate() {
        let text = "Verse 1:\nSing with joy\n\nChorus:\nAll together\n\nChorus";
        let saved = make(&Library::default(), &pb::ProposeSong { text: text.into(), ..Default::default() }, sections(text, false).unwrap()).unwrap();
        let id = saved.id.clone();
        let lib = Library::from_model(&m::Library { presentations: vec![saved], ..Default::default() });
        let request = pb::ProposeSong { text: text.into(), auto_reflow: true, ..Default::default() };
        let pb::response::Result::SongProposal(same) = propose(&lib, None, &[], &request).unwrap() else { panic!("song") };
        assert_eq!(same.presentation.unwrap().id, id);
        let other = pb::ProposeSong { text: text.strip_suffix("\n\nChorus").unwrap().into(), ..request };
        let pb::response::Result::SongProposal(new) = propose(&lib, None, &[], &other).unwrap() else { panic!("song") };
        assert_ne!(new.presentation.unwrap().id, id);
    }

    #[test]
    fn resolves_a_named_repeat_and_returns_the_source_line_of_an_ambiguous_one() {
        let text = "Bait 1:\nNyanyikan lagu baru\n\nReff:\nKami bersyukur\n\nReff:\nAku bersyukur\n\nReff";
        let request = pb::ProposeSong { text: text.into(), auto_reflow: true, report_section_issues: true, ..Default::default() };
        let pb::response::Result::SongProposal(proposal) = propose(&Library::default(), None, &[], &request).unwrap() else { panic!("song") };
        assert!(proposal.presentation.is_none());
        let issue = proposal.section_issue.unwrap();
        assert_eq!((issue.line, issue.heading.as_str(), issue.ambiguous), (10, "Reff", true));
        assert_eq!(issue.choices.iter().map(|choice| choice.reference.as_str()).collect::<Vec<_>>(), ["Chorus 1", "Chorus 2"]);
        let old_request = pb::ProposeSong { report_section_issues: false, ..request };
        assert_eq!(propose(&Library::default(), None, &[], &old_request).unwrap_err().code, ErrorCode::BadRequest as i32);
        let (_, order) = sections(&format!("{text} 2"), false).unwrap();
        assert_eq!(order, [0, 1, 2, 2]);
        let (_, forward) = sections("Reff\n\nBait 1:\nNyanyikan lagu baru\n\nReff:\nKami bersyukur", false).unwrap();
        assert_eq!(forward, [1, 0, 1]);
        assert!(sections("Bait 1 4294967295x:\nSing with joy", false).unwrap_err().too_many_repeats);
        let (groups, order) = sections("One lyric\n\nOther lyric\n\nOne lyric\n\nOther lyric", false).unwrap();
        assert_eq!(groups.iter().map(|(name, _)| name.as_str()).collect::<Vec<_>>(), ["Section 1", "Section 2"]);
        assert_eq!(order, [0, 1, 0, 1]);
    }

    #[test]
    fn section_names_of_other_languages_are_not_sung() {
        for (text, names) in [
            ("Estrofa 1\nCantaré\n\nCoro:\nGloria\n\nEstrofa 2\nVen\n\nCoro", ["Verse 1", "Chorus", "Verse 2"]),
            ("1. Strophe\nLobe den Herren\n\nRefrain\nKyrie\n\n2. Strophe\nDer alles", ["Verse 1", "Chorus", "Verse 2"]),
            ("Verso 1\nGrande\n\nRefrão:\nSanto\n\nPonte\nVem", ["Verse 1", "Chorus", "Bridge"]),
            ("第一節\n奇異恩典\n\n【副歌】\n哈利路亞\n\n橋段：\n主啊", ["Verse 1", "Chorus", "Bridge"]),
            ("1절\n나 같은 죄인\n\n후렴\n할렐루야\n\n2절\n큰 죄악", ["Verse 1", "Chorus", "Verse 2"]),
            ("1番\nいつくしみ深き\n\nサビ\nハレルヤ\n\n2番\n友なるイエス", ["Verse 1", "Chorus", "Verse 2"]),
            ("Câu 1\nĐêm thánh\n\nĐiệp khúc:\nHát lên\n\nCâu 2\nVô cùng", ["Verse 1", "Chorus", "Verse 2"]),
            ("1 куплет\nСвятая ночь\n\nПрипев:\nАллилуйя\n\n2 куплет\nТихо", ["Verse 1", "Chorus", "Verse 2"]),
        ] {
            let (groups, _) = sections(text, false).unwrap();
            assert_eq!(groups.iter().map(|(name, _)| name.as_str()).collect::<Vec<_>>(), names, "{text}");
        }
        let (groups, _) = sections("副歌：哈利路亞\n讚美主", false).unwrap();
        assert_eq!(groups[0].1, ["哈利路亞", "讚美主"], "lyrics behind a full-width colon");
    }

    #[test]
    fn identical_numbered_parts_share_one_definition_but_a_short_chorus_is_distinct() {
        let same = "[Chorus 2]\n[Verse 1]\nA\n[Chorus 1]\nSing together\nOne song\n[Bridge]\nSing together\nOne song\n[Chorus 2]\nSing together\nOne song\n[Chorus]";
        let (groups, order) = sections(same, false).unwrap();
        assert_eq!(groups.iter().map(|g| g.0.as_str()).collect::<Vec<_>>(), ["Verse 1", "Chorus 1", "Bridge"]);
        assert_eq!(order, [1, 0, 1, 2, 1, 1]);
        let short = "[Chorus]\nSing together\nOne song\nD\n[Chorus 2]\nSing together\nOne song\n[Chorus 1]";
        let (groups, order) = sections(short, false).unwrap();
        assert_eq!(groups.len(), 2);
        assert_eq!(order, [0, 1, 0]);
        assert_eq!(sections("[Chorus 1]\nSing together\nOne song\n[Chorus 2]\nSing together\n\nOne song", true).unwrap().0.len(), 2);
    }

    #[test]
    fn compact_headings_keep_the_number_of_each_variant_and_repeat() {
        let text = "[Bait2]\nGood evening\n[Bait1]\nGood morning\n[Reff1]\nOpen the door\n[Reff2]\nClose the door\n[Verse1]\n[Reff1 2×]";
        let (groups, order) = sections(text, false).unwrap();
        assert_eq!(groups.iter().map(|(name, _)| name.as_str()).collect::<Vec<_>>(),
            ["Verse 2", "Verse 1", "Chorus 1", "Chorus 2"]);
        assert_eq!(order, [0, 1, 2, 3, 1, 2, 2]);
        assert!(sections(&format!("{text}\n[Reff]"), false).unwrap_err().ambiguous);
    }

    #[test]
    fn copies_the_saved_song_order_for_today_without_changing_the_library() {
        let text = "Verse 1:\nIndah kasih-Nya\n\nChorus:\nKami bersyukur";
        let saved = make(&Library::default(), &pb::ProposeSong {
            name: "Nyanyian Baru".into(), ..Default::default()
        }, sections(text, false).unwrap()).unwrap();
        // Imported titles can have extra spaces. Keep the original metadata.
        let saved = m::Presentation { name: " Nyanyian Baru \u{a0}".into(), ..saved };
        let (id, verse, chorus) = (saved.id.clone(), saved.groups[0].id.clone(), saved.groups[1].id.clone());
        let lib = Library::from_model(&m::Library { presentations: vec![saved], ..Default::default() });
        let request = pb::ProposeSong {
            text: "Judul: Nyanyian Baru\nC:\nKami bersyukur\n\nV1:\nIndah kasih-Nya\n\nC 2×".into(),
            auto_reflow: true, reuse_with_item_order: true, report_section_issues: true, ..Default::default()
        };
        let pb::response::Result::SongProposal(proposal) = propose(&lib, None, &[], &request).unwrap() else { panic!("proposal") };
        assert_eq!(proposal.presentation.unwrap().id, id);
        assert_eq!(proposal.item_group_order, [chorus.clone(), verse, chorus.clone(), chorus]);
        assert_eq!(lib.presentation(&id).unwrap().doc.groups[0].name, "Verse 1");
        let same = pb::ProposeSong { text: text.into(), name: "Nyanyian Baru".into(), ..request };
        let pb::response::Result::SongProposal(proposal) = propose(&lib, None, &[], &same).unwrap() else { panic!("song") };
        let existing = proposal.presentation.unwrap();
        assert_eq!(existing.id, id);
        assert_eq!(existing.name, " Nyanyian Baru \u{a0}");
        assert!(proposal.item_group_order.is_empty());
    }
}
