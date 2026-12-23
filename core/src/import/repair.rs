//! PPTX edits are staged before the booth commits them. Only the booth worker
//! can open the private source. A browser can name a deck, never a file.
use super::*;
use engine::import::pptx::Deck;
use prost::Message;

#[derive(Default)]
pub(super) struct Review {
    pub editable: bool,
    pub complex: Vec<u32>,
    pub overflow: Vec<u32>,
}

pub(super) fn cache(out: &Path, source: &[u8], edits: Option<&pb::ImportDeck>) -> std::io::Result<()> {
    std::fs::write(out.join("source.pptx"), source)?;
    if let Some(edits) = edits {
        std::fs::write(out.join("corrections.pb"), edits.encode_to_vec())?;
    }
    Ok(())
}

// Pages are numbered by their physical position on disk, even after
// the operator drags them to a different position in the rundown.
pub(super) struct Revision<'a> {
    pub history: &'a pb::ImportDeck,
    pub native: Option<Vec<u8>>,
    pub id: &'a str,
    pub play_steps: bool,
    previous: &'a DeckImport,
    candidates: BTreeMap<u32, u32>,
}

impl Revision<'_> {
    pub fn reusable(&self, missing: &[MissingFont], review: &Review) -> Vec<u32> {
        let old = self.previous;
        self.candidates.iter().filter_map(|(&page, &position)| {
            let same_fonts = old.missing_fonts.iter().filter(|f| f.slides.contains(&position)).map(|f| &f.family)
                .eq(missing.iter().filter(|f| f.slides.contains(&page)).map(|f| &f.family));
            (same_fonts && old.overflow_pages.contains(&position) == review.overflow.contains(&page)
                && old.review_pages.contains(&position) == review.complex.contains(&page)).then_some(page)
        }).collect()
    }
}

pub(super) fn rebuild(dir: &Path, req: &pb::ImportDeck, system_fonts: bool, progress: &DeckUpdates,
    current: Option<&SourceDeck>) -> Result<Imported, String> {
    if req.styles.is_empty() && req.page_edits.is_empty() && req.fonts.is_empty() && req.paragraphs.is_empty() && req.moves.is_empty() && req.inserts.is_empty() && req.removals.is_empty()
        && (req.edit_base == 0 || req.edit_base == req.source_revision) {
        return Err("Select a PowerPoint file and a correction.".into());
    }
    let (source, history, order) = source(dir, req, current)?;
    let entry = current.ok_or(native::CHANGED)?;
    let previous = entry.doc.deck.as_ref().ok_or(native::CHANGED)?;
    let mut last = pb::ImportDeck::default();
    let native = if req.edit_base > 0 {
        let (baseline, prior) = native::input(&source, req)?;
        last = prior;
        let mut deck = engine::import::pptx::read(&baseline)?;
        apply(&mut deck, &history)?;
        Some(engine::import::pptx::rewrite(&baseline, &deck)?)
    } else { None };
    let mut candidates = BTreeMap::new();
    if req.fonts.is_empty() && last.fonts.is_empty() {
        let affected = [req, &last].into_iter().flat_map(|r| r.moves.iter().map(|m| m.page)
            .chain(r.paragraphs.iter().map(|p| p.page))
            .chain(r.inserts.iter().map(|p| p.page))
            .chain(r.styles.iter().map(|p| p.page))
            .chain(r.page_edits.iter().map(|p| p.page))
            .chain(r.removals.iter().map(|p| p.page))).collect::<std::collections::BTreeSet<_>>();
        for (i, &original) in order.iter().enumerate() {
            let page = i as u32 + 1;
            if !affected.contains(&page) { candidates.insert(original as u32 + 1, page); }
        }
    }
    let play_steps = entry.doc.groups[0].slides.first().and_then(pptx_page).is_some();
    let revision = Revision { play_steps, history: &history, previous, candidates, native, id: &req.source_id };
    let mut copy = import_named(&source, "PPT", system_fonts, dir, None, Some(&revision), progress)?;
    // The reader renders in source order. Restore the operator's order and
    // keep stable source numbers on slide IDs for the next correction.
    let slides = &mut copy.doc.groups[0].slides;
    let mut positions = vec![0; order.len()];
    let mut pages: Vec<Vec<Slide>> = Vec::new();
    for slide in std::mem::take(slides) {
        if motion::step(&slide) == 0 { pages.push(Vec::new()); }
        pages.last_mut().ok_or(native::CHANGED)?.push(slide);
    }
    if pages.len() != order.len() { return Err(native::CHANGED.into()); }
    let prior = &entry.doc.groups[0].slides;
    for (position, &original) in order.iter().enumerate() {
        positions[original] = position;
        for (step, mut slide) in pages[original].drain(..).enumerate() {
            slide.label = if step == 0 { (position + 1).to_string() } else { format!("{}.{step}", position + 1) };
            // Unchanged pages can reuse the PNGs without decoding them. Keep
            // the measured effect region with the matching original click.
            if let Some(old) = prior.get(slides.len()).filter(|s| s.id == slide.id) {
                for (phase, saved) in slide.pptx_phases.iter_mut().zip(&old.pptx_phases) {
                    if phase.transition == saved.transition && phase.bounds.is_none() {
                        phase.bounds = saved.bounds;
                    }
                }
            }
            if req.edit_base > 0 {
                let old = prior.get(slides.len()).filter(|s| s.id == slide.id).ok_or(native::CHANGED)?;
                slide.enabled = old.enabled;
                slide.notes.clone_from(&old.notes);
                slide.actions.clone_from(&old.actions);
                slide.completion.clone_from(&old.completion);
            }
            slides.push(slide);
        }
    }
    if req.edit_base > 0 && slides.len() != prior.len() { return Err(native::CHANGED.into()); }
    if req.edit_base > 0 {
        copy.doc.name.clone_from(&entry.doc.name);
        copy.doc.library.clone_from(&entry.doc.library);
        copy.doc.groups[0].name.clone_from(&entry.doc.groups[0].name);
    }
    if let Some(deck) = &mut copy.doc.deck {
        if req.edit_base > 0 { deck.original_id.clone_from(&previous.original_id); }
        let remap = |pages: &mut Vec<u32>| {
            for n in pages.iter_mut() { *n = (positions[*n as usize - 1] + 1) as u32; }
            pages.sort_unstable();
        };
        remap(&mut deck.overflow_pages);
        remap(&mut deck.review_pages);
        for font in &mut deck.missing_fonts { remap(&mut font.slides); }
    }
    Ok(copy)
}

pub(super) fn source(dir: &Path, req: &pb::ImportDeck, current: Option<&SourceDeck>)
    -> Result<(PathBuf, pb::ImportDeck, Vec<usize>), String> {
    let id = &req.source_id;
    let changed = "Open the current PowerPoint and try again.";
    let current = current.ok_or(changed)?;
    if !(id.starts_with("deck-") || id.starts_with("plan-deck-")) || id.len() > 240
        || !id.bytes().all(|c| c.is_ascii_alphanumeric() || matches!(c, b'-' | b'_'))
        || req.library != "PPT" || req.refresh_canva || !req.canva_url.is_empty()
        || current.doc.id != *id || current.doc.groups.len() != 1
        || !current.doc.deck.as_ref().is_some_and(|d| d.editable_source && d.pictures == DeckPictures::Renderer)
        || req.edit_base > req.source_revision
        || (req.source_revision != 0 || !req.moves.is_empty()) && current.revision != req.source_revision {
        return Err(changed.into());
    }
    let slides = &current.doc.groups[0].slides;
    let prefix = format!("{id}-s");
    let count = slides.iter().filter(|s| motion::step(s) == 0).count();
    let mut seen = vec![false; count];
    let mut order = Vec::with_capacity(count);
    for slide in slides {
        if motion::step(slide) != 0 { continue; }
        let at = slide.id.strip_prefix(&prefix).and_then(|s| s.parse::<usize>().ok())
            .and_then(|n| n.checked_sub(1)).ok_or(changed)?;
        if at >= count || std::mem::replace(&mut seen[at], true) { return Err(changed.into()); }
        order.push(at);
    }
    let original = |n: u32| order.get(n.wrapping_sub(1) as usize)
        .map(|at| *at as u32 + 1).ok_or(changed);
    let base = folder(dir, &current.doc).ok_or(changed)?;
    let mut history = match std::fs::read(base.join("corrections.pb")) {
        Ok(bytes) => pb::ImportDeck::decode(&*bytes).map_err(|_| "The previous corrections are unreadable.")?,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => pb::ImportDeck::default(),
        Err(_) => return Err("Reimport the original PowerPoint file.".into()),
    };
    history.path = req.path.clone();
    // Preserve the root through multiple saved corrections. A fresh import
    // with an identical filename must not acquire the same page identity.
    if history.source_id.is_empty() { history.source_id = id.clone(); }
    history.fonts.extend_from_slice(&req.fonts);
    for mut edit in req.paragraphs.iter().cloned() {
        edit.page = original(edit.page)?;
        history.paragraphs.push(edit);
    }
    for mut edit in req.moves.iter().cloned() {
        edit.page = original(edit.page)?;
        history.moves.push(edit);
    }
    for mut edit in req.inserts.iter().cloned() {
        edit.page = original(edit.page)?;
        history.inserts.push(edit);
    }
    for mut edit in req.removals.iter().cloned() {
        edit.page = original(edit.page)?;
        history.removals.push(edit);
    }
    for mut edit in req.styles.iter().cloned() {
        edit.page = original(edit.page)?;
        history.styles.push(edit);
    }
    for mut edit in req.page_edits.iter().cloned() {
        edit.page = original(edit.page)?;
        history.page_edits.push(edit);
    }
    if history.styles.len() > 1024
        || history.page_edits.len() > 250
        || history.inserts.len() > 128
        || history.removals.len() > 1024
        || history.fonts.len() > 64
        || history.paragraphs.len() > 512
        || history.moves.len() > 1024
    {
        return Err("Too many corrections. Reimport the revised original.".into());
    }
    let source = base.join("source.pptx");
    if !source.is_file() { return Err("Reimport the original PowerPoint file.".into()); }
    Ok((source, history, order))
}

pub(super) fn apply(deck: &mut Deck, edits: &pb::ImportDeck) -> Result<(), String> {
    for change in &edits.paragraphs {
        let error = "Check the original paragraph. Only unique, plain text can be corrected.";
        let page = deck.slides.get_mut(change.page.checked_sub(1).ok_or(error)? as usize).ok_or(error)?;
        let text = page.paragraphs.get_mut(change.paragraph as usize).ok_or(error)?;
        if change.original != *text || text.trim().is_empty() || change.replacement.trim().is_empty()
            || change.replacement.len() > 4096 || change.replacement.chars().any(char::is_control) {
            return Err(error.into());
        }
        let mut boxes = page.slide.elements.iter_mut().filter_map(|e| match e {
            Element::Text(t) if t.text.matches(text.as_str()).count() > 0 => Some(t),
            _ => None,
        });
        let field = boxes.next().ok_or(error)?;
        if boxes.next().is_some() || field.text.matches(text.as_str()).count() != 1 {
            return Err(error.into());
        }
        field.text = field.text.replacen(text.as_str(), &change.replacement, 1);
        if page.title == *text { page.title.clone_from(&change.replacement); }
        text.clone_from(&change.replacement);
    }
    for change in &edits.fonts {
        if change.family.is_empty() || change.replacement.trim().is_empty() || change.replacement.len() > 256
            || change.replacement.contains(',') || change.family == change.replacement {
            return Err("Select a different installed font.".into());
        }
        let mut applied = false;
        for page in &mut deck.slides {
            let mut found = false;
            for e in &mut page.slide.elements {
                if let Element::Text(t) = e && t.font == change.family {
                    t.font.clone_from(&change.replacement);
                    found = true;
                }
            }
            if found {
                page.fonts.remove(&change.family);
                page.fonts.insert(change.replacement.clone());
                applied = true;
            }
        }
        if !applied { return Err("This font is in mixed formatting. Use the original file or export a PDF.".into()); }
    }
    for edit in &edits.page_edits {
        let page = deck
            .slides
            .get_mut(edit.page.wrapping_sub(1) as usize)
            .ok_or(native::CHANGED)?;
        page.edit_effects(edit.alpha, &edit.transition, &edit.effect)?;
    }
    for style in &edits.styles {
        let page = deck
            .slides
            .get_mut(style.page.wrapping_sub(1) as usize)
            .ok_or(native::CHANGED)?;
        let idx = style.element as usize;
        if !page.movable(idx) || style.rgb.is_some_and(|v| v > 0xffffff) {
            return Err(native::CHANGED.into());
        }
        let rgb = style.rgb.map(|v| {
            [
                (v >> 16) as f32 / 255.,
                ((v >> 8) & 255) as f32 / 255.,
                (v & 255) as f32 / 255.,
                1.,
            ]
        });
        match page.slide.elements.get_mut(idx) {
            Some(Element::Text(t)) => {
                if let Some(v) = style.size {
                    if !(4.0..=1024.).contains(&v) {
                        return Err(native::CHANGED.into());
                    }
                    t.size = v;
                }
                if let Some(v) = style.bold {
                    t.bold = v;
                }
                if let Some(v) = style.italic {
                    t.italic = v;
                }
                if let Some(v) = rgb {
                    t.color = v;
                }
            }
            Some(Element::Shape { color, .. }) => {
                let next = rgb.ok_or(native::CHANGED)?;
                if next != *color {
                    page.gradients.remove(&idx);
                    *color = next;
                }
            }
            _ => return Err(native::CHANGED.into()),
        }
    }
    for change in &edits.moves {
        layout::apply(deck, change)?;
    }
    if !edits.paragraphs.is_empty() || !edits.styles.is_empty() || !edits.fonts.is_empty() || !edits.moves.is_empty() {
        for page in &mut deck.slides {
            page.sync_text_runs();
        }
    }
    for edit in &edits.removals {
        let page = deck.slides.get_mut(edit.page.wrapping_sub(1) as usize).ok_or(native::CHANGED)?;
        page.remove_object(edit.element as usize)?;
    }
    for edit in &edits.inserts {
        let page = deck.slides.get_mut(edit.page.wrapping_sub(1) as usize).ok_or(native::CHANGED)?;
        let rect=edit.rect.as_slice().try_into().map_err(|_| "PPTX_UNSUPPORTED")?;
        if let Some(rgb)=edit.rectangle_rgb {page.add_rectangle(rect,rgb)?;}
        else{page.add_text(&edit.text,rect, edit.size, edit.light)?;}
    }
    Ok(())
}

pub(super) fn inspect(deck: &Deck, missing: &mut [MissingFont], r: &mut renderer::Renderer, review: &mut Review) {
    // Bound the shortlist and shape real text, using the same renderer and
    // box geometry as the import. Measure the final layout on every page.
    let candidates: Vec<_> = ["Aptos", "Calibri", "Arial", "Segoe UI", "Noto Sans", "Georgia",
        "Cambria", "Times New Roman", "Microsoft YaHei", "Microsoft JhengHei", "Noto Sans CJK SC",
        "Noto Sans SC", "Malgun Gothic", "Yu Gothic", "DejaVu Sans", "Liberation Sans",
        "Carlito", "Caladea", "Arimo", "Tinos", "Cousine"]
        .into_iter().filter(|name| r.has_font(name)).collect();
    for (i, page) in deck.slides.iter().enumerate() {
        if page.missing_media
            || page.approximate
            || page.skipped > 0
            || page.mixed_fonts
            || page.simplified_motion
            || page.clicks > page.builds.len()
        {
            review.complex.push(i as u32 + 1);
        }
        if page.slide.elements.iter().any(|e| {
            let Element::Text(t) = e else { return false; };
            let [x,y,w,h] = t.rect;
            let [sw,sh] = page.slide.size;
            let element = crate::slides::text(t, &t.text, 1., 1.);
            x < -1. || y < -1. || x + w > sw + 1. || y + h > sh + 1.
                || r.deck_font_score(&element).is_some_and(|(glyphs, overflow, _, _)| glyphs > 0 || overflow)
        }) { review.overflow.push(i as u32 + 1); }
    }
    for font in missing {
        let samples: Vec<_> = font.slides.iter().filter_map(|n| deck.slides.get((*n - 1) as usize))
            .flat_map(|p| &p.slide.elements).filter_map(|e| match e {
                Element::Text(t) if t.font.split(", ").next() == Some(font.family.as_str()) && !t.text.trim().is_empty() => Some(t),
                _ => None,
            }).take(12).collect();
        if samples.is_empty() { continue; }
        let mut ranked = Vec::new();
        for &name in &candidates {
            let mut cost = (0usize, 0usize, 0usize, 0u64);
            for t in &samples {
                let mut element = crate::slides::text(t, &t.text, 1., 1.);
                if let renderer::Element::Text { font, .. } = &mut element { *font = name.to_owned(); }
                if let Some((missing, overflow, lines, shrink)) = r.deck_font_score(&element) {
                    cost.0 += missing;
                    cost.1 += usize::from(overflow);
                    cost.2 += lines;
                    cost.3 += shrink as u64;
                }
            }
            if cost.0 == 0 { ranked.push((cost, name)); }
        }
        let preferred = font_bank::alternative(&font.family);
        ranked.sort_by_key(|&(cost, name)| (cost, Some(name) != preferred));
        font.substitutes = ranked.into_iter().take(5).map(|v| v.1.to_owned()).collect();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::{import::pptx::DeckSlide, model::TextBox};

    #[test]
    fn plain_text_repair_preserves_notes_and_builds_and_refuses_ambiguous_matches() {
        let mut page = DeckSlide::default();
        page.paragraphs = vec!["Awal".into()];
        page.title = "Awal".into();
        page.notes = "private".into();
        page.appear = vec![2];
        page.fonts.insert("Missing".into());
        let field = Element::Text(TextBox {
            font: "Missing".into(), text: "Awal".into(), ..Default::default()
        });
        page.slide.elements = vec![field.clone(), field];
        let mut deck = Deck { size_emu: [1, 1], slides: vec![page], embedded: vec![], media: Default::default() };
        let changes = pb::ImportDeck {
            paragraphs: vec![pb::ParagraphChange {
                page: 1, paragraph: 0, original: "Awal".into(), replacement: "Awal 新".into(),
            }],
            fonts: vec![pb::FontChange { family: "Missing".into(), replacement: "Noto Sans".into() }],
            ..Default::default()
        };
        assert!(apply(&mut deck, &changes).is_err());
        deck.slides[0].slide.elements.pop();
        apply(&mut deck, &changes).unwrap();
        let p = &deck.slides[0];
        assert_eq!((&*p.title, &*p.notes), ("Awal 新", "private"));
        assert_eq!(p.paragraphs, ["Awal 新"]);
        assert_eq!(p.appear, [2]);
        assert_eq!(p.fonts.iter().next().unwrap(), "Noto Sans");
        let Element::Text(field) = &p.slide.elements[0] else { panic!() };
        assert_eq!((&*field.font, &*field.text), ("Noto Sans", "Awal 新"));
        assert!(apply(&mut deck, &changes).is_err(), "stale source");
    }
}
