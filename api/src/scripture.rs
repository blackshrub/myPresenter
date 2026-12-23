//! Bible requests answered on the API thread (looking up and searching 31,000 verses must never
//! cost the frame thread a frame); making a scripture presentation ends in an edit the core applies.

use crate::library::{Library, error};
use crate::pb::{self, ErrorCode};
use engine::bible::{self, Bible};
use engine::model::Action;

pub fn list(bibles: &crate::Bibles) -> pb::response::Result {
    pb::response::Result::Bibles(pb::BibleList { bibles: bibles.list() })
}

fn passages(b: &Bible, reference: &str) -> Result<Vec<bible::Passage>, pb::Error> {
    let ps = b.parse_reference(reference).map_err(|e| error(ErrorCode::BadRequest, e))?;
    if let Some(p) = ps.iter().find(|p| b.book(p.book).is_none()) {
        return Err(error(
            ErrorCode::NotFound,
            format!("{} has no {}", b.abbreviation, b.label(p)),
        ));
    }
    Ok(ps)
}

pub fn lookup(
    bibles: &crate::Bibles,
    l: &pb::LookupScripture,
) -> Result<pb::response::Result, pb::Error> {
    let b = bibles.find(&l.bible)?;
    let ps = passages(&b, &l.reference)?;
    let mut verses = Vec::new();
    for p in &ps {
        let book = b.book(p.book).map(|x| x.name.clone()).unwrap_or_default();
        verses.extend(
            b.verses(p)
                .into_iter()
                .map(|(chapter, verse, text)| pb::Verse {
                    book: book.clone(),
                    chapter,
                    verse,
                    text: text.to_owned(),
                }),
        );
    }
    if verses.is_empty() {
        return Err(error(
            ErrorCode::NotFound,
            format!("{} has no verses for {}", b.abbreviation, l.reference),
        ));
    }
    let label = ps.iter().map(|p| b.label(p)).collect::<Vec<_>>().join("; ");
    Ok(pb::response::Result::Scripture(pb::Scripture {
        label,
        bible: b.abbreviation.clone(),
        verses,
    }))
}

pub fn search(
    bibles: &crate::Bibles,
    s: &pb::SearchScripture,
) -> Result<pb::response::Result, pb::Error> {
    let b = bibles.find(&s.bible)?;
    let limit = if s.limit == 0 { 50 } else { s.limit as usize };
    let hits = b
        .search(&s.query, limit)
        .into_iter()
        .map(|(book, c, v)| {
            let p = bible::Passage {
                book,
                start: (c, v),
                end: (c, v),
            };
            let text = b
                .verses(&p)
                .first()
                .map(|x| x.2.to_owned())
                .unwrap_or_default();
            pb::ScriptureHit {
                label: b.label(&p),
                // Indonesian book names always parse back; a Bible's own may not (约翰福音 3:16)
                reference: bible::label(&p, "id"),
                text,
            }
        })
        .collect();
    Ok(pb::response::Result::ScriptureHits(pb::ScriptureHits {
        hits,
    }))
}

/// The scripture presentation `m` asks for, styled like the library's existing scripture slides
/// (the first text box found there; the church's are OpenSans Bold 48, centred).
pub fn make(
    bibles: &crate::Bibles,
    lib: &Library,
    m: &pb::MakeScripture,
) -> Result<engine::model::Presentation, pb::Error> {
    let b = bibles.find(&m.bible)?;
    let ps = passages(&b, &m.reference)?;
    let library = "Ayat";
    let style = lib
        .presentations()
        .filter(|e| e.doc.library == library)
        .flat_map(|e| {
            e.doc
                .groups
                .iter()
                .flat_map(|g| g.slides.iter())
                .flat_map(|s| s.elements.iter())
                .cloned()
                .collect::<Vec<_>>()
        })
        .find_map(|e| match e {
            // Our own two boxes have already had the footer carved out. Using
            // one again would shrink each subsequent verse in a fresh Library.
            engine::model::Element::Text(t) if !t.text.trim().is_empty()
                && t.name != bible::VERSE_BOX && t.name != bible::REFERENCE_BOX => Some(t),
            _ => None,
        })
        .unwrap_or_else(default_style);
    let opts = bible::SlideOptions {
        verse_numbers: m.verse_numbers,
        max_chars: if m.max_chars == 0 {
            if m.fit_outputs && m.slide_parts == 0 { usize::MAX } else { 260 }
        } else {
            m.max_chars as usize
        },
        translation_in_reference: m.translation_in_reference,
        slide_parts: if (1..=12).contains(&m.slide_parts) { m.slide_parts as usize } else { 0 },
    };
    let doc = bible::scripture_presentation(&b, &ps, &crate::new_id(), library, &style, &opts);
    if doc.groups.iter().all(|g| g.slides.is_empty()) {
        return Err(error(
            ErrorCode::NotFound,
            format!("{} has no verses for {}", b.abbreviation, m.reference),
        ));
    }
    Ok(doc)
}

/// What the library's presentations usually do on their first slide: the look most of them switch to,
/// and per stage screen the layout most of them pick ("nothing" counts as a choice). The church's
/// scripture: look Ayat (197 of 385), Stage Screen Lirik (220), Multiview untouched (281).
pub(crate) fn house_start(lib: &Library, library: &str) -> Vec<Action> {
    let firsts: Vec<&[Action]> = lib
        .presentations()
        .filter(|e| e.doc.library == library)
        .filter_map(|e| e.doc.groups.iter().flat_map(|g| g.slides.iter()).next())
        .map(|s| s.actions.as_slice())
        .collect();
    fn most<'a>(values: impl Iterator<Item = Option<&'a Action>>) -> Option<Action> {
        let mut counts: Vec<(Option<&Action>, usize)> = Vec::new();
        for v in values {
            match counts.iter_mut().find(|(c, _)| *c == v) {
                Some((_, n)) => *n += 1,
                None => counts.push((v, 1)),
            }
        }
        counts
            .into_iter()
            .max_by_key(|(_, n)| *n)
            .and_then(|(v, _)| v.cloned())
    }
    let mut out: Vec<Action> = most(
        firsts
            .iter()
            .map(|f| f.iter().find(|a| matches!(a, Action::AudienceLook { .. }))),
    )
    .into_iter()
    .collect();
    let mut screens: Vec<&str> = Vec::new();
    for a in firsts.iter().flat_map(|f| f.iter()) {
        if let Action::StageLayout { screen_id, .. } = a
            && !screens.contains(&screen_id.as_str())
        {
            screens.push(screen_id);
        }
    }
    for id in screens {
        out.extend(most(firsts.iter().map(|f| {
            f.iter()
                .find(|a| matches!(a, Action::StageLayout { screen_id, .. } if screen_id == id))
        })));
    }
    out
}

/// White, centred, OpenSans Bold 48 in the middle of the slide, as the church's scripture slides.
pub(crate) fn default_style() -> engine::model::TextBox {
    engine::model::TextBox {
        name: "Ayat".into(),
        rect: [360.0, 95.0, 1200.0, 530.0],
        font: "OpenSans-Bold".into(),
        size: 48.0,
        bold: true,
        color: [1.0, 1.0, 1.0, 1.0],
        align: engine::model::Align::Center,
        valign: engine::model::VAlign::Middle,
        ..Default::default()
    }
}
