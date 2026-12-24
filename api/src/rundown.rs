//! Templates and rundowns as the core holds them (docs/philosophy.md): whole-object edits checked
//! against revisions, template-level items locked in rundowns, the live progress outside revisions.

use crate::library::{error, Entry, Library};
use crate::{convert, pb};
use engine::model as m;
use pb::ErrorCode;
use std::collections::HashSet;
use std::sync::Arc;

pub type Applied = (Vec<pb::event::Kind>, pb::Done);

fn bad(what: impl Into<String>) -> pb::Error {
    error(ErrorCode::BadRequest, what)
}

fn stale(what: &str, id: &str, base: u64, current: u64) -> pb::Error {
    let mut err = error(ErrorCode::StaleRevision, format!("{what} {id} changed since revision {base}"));
    err.current_revision = current;
    err
}

/// `id` unless it is empty or taken, else a new one; remembered in `seen`.
fn fresh(id: &str, seen: &mut HashSet<String>) -> String {
    let id = if id.is_empty() || seen.contains(id) { crate::new_id() } else { id.to_owned() };
    seen.insert(id.clone());
    id
}

fn receives(r: m::Receives) -> i32 {
    (match r {
        m::Receives::Nothing => pb::Receives::Nothing,
        m::Receives::Decks => pb::Receives::Decks,
        m::Receives::Announcements => pb::Receives::Announcements,
    }) as i32
}

fn receives_back(r: i32) -> m::Receives {
    match pb::Receives::try_from(r) {
        Ok(pb::Receives::Decks) => m::Receives::Decks,
        Ok(pb::Receives::Announcements) => m::Receives::Announcements,
        _ => m::Receives::Nothing,
    }
}

pub fn item(i: &m::Item, template: bool) -> pb::Item {
    use pb::item::Kind as K;
    use pb::playlist_item::Kind as P;
    let kind = match convert::playlist_item(&i.kind).kind.expect("every item has a kind") {
        P::Presentation(p) => K::Presentation(p),
        P::Media(x) => K::Media(x),
        P::Placeholder(n) | P::Header(n) => K::Placeholder(n), // headers became segments at cutover
        P::Cue(n) => K::Cue(n),
        P::StageNote(t) => K::StageNote(t),
        P::Laptop(n) => K::Laptop(n),
    };
    pb::Item {
        id: i.id.clone(),
        level: if template { pb::ItemLevel::Template } else { pb::ItemLevel::Rundown } as i32,
        kind: Some(kind),
        operator_note: i.operator_note.clone(),
        duration_seconds: i.plan.duration_seconds,
        placement: i.plan.placement.as_ref().map(|p| pb::PlanPlacement {
            anchor_item_id: p.anchor_item_id.clone(),
            position: match p.position {
                m::PlanPosition::Before => pb::PlanPosition::Before,
                m::PlanPosition::After => pb::PlanPosition::After,
            } as i32,
            slide_index: p.slide_index,
        }),
        clarification: i.plan.clarification.as_ref().map(|c| pb::PlanClarification {
            question: c.question.clone(), answer: c.answer.clone(),
        }),
        library_category: i.plan.library_category.clone(),
        planning_title: i.plan.planning_title.clone(),
        liturgy_text: i.plan.liturgy_text.clone(),
        sung_language: i.plan.sung_language.clone(),
        sequence_id: i.plan.sequence_id.clone(),
        speaker: i.plan.speaker.clone(),
        topic: i.plan.topic.clone(),
    }
}

/// A myPlan package has a library ID before the booth has received the pages.
pub fn prepared_canva(id: &str) -> bool {
    id.strip_prefix("canva-p").is_some_and(|key| key.len() == 32 && key.bytes().all(|b| b.is_ascii_hexdigit()))
}

// Imported readings can share the collection used for scriptures. Keep
// the authored library on the presentation, including in the song editor.
pub(crate) fn planning_library(p: &m::Presentation) -> &str {
    match p.library.as_str() {
        "Ayat" | "Others" if p.bible_reference.is_none()
            && crate::search::liturgy_title(&crate::search::fold(&p.name)) => "Liturgi",
        library => library,
    }
}

// The linked source owns the category. A card can change its title or
// display preset independently, and a placeholder can have an intended type.
pub(crate) fn bind_source<'a>(card: &mut m::Item, lookup: impl FnOnce(&str) -> Option<&'a m::Presentation>) -> bool {
    use m::PlaylistItem::*;
    let category = match &card.kind {
        Media { path, .. } if m::is_picture(path) || m::is_video(path) => "Media",
        Presentation { presentation_id: Some(id), .. } if !id.trim().is_empty() => match lookup(id) {
            Some(p) => match planning_library(p) {
                "Song" | "SING" => "Song",
                "Liturgy" | "Liturgi" => "Liturgi",
                "Ayat" | "Ayat Alkitab" | "Bible passage" => "Ayat",
                "PPT" => "PPT",
                "Teks rundown" => "Teks rundown",
                _ => return false,
            },
            None if prepared_canva(id) && card.plan.library_category == "PPT" => "PPT",
            None => return false,
        },
        Media { .. } | Presentation { .. } => return false,
        _ => return true,
    };
    if card.plan.library_category != category {
        card.plan.library_category = category.into();
    }
    true
}

fn clock_minute(value: Option<u32>) -> Result<Option<u32>, pb::Error> {
    if value.is_some_and(|v| v >= 24 * 60) {
        return Err(bad("an invalid rundown time"));
    }
    Ok(value)
}

/// The model item for `i`, with `id` (the caller picks it).
fn item_back(i: &pb::Item, id: String) -> Result<m::Item, pb::Error> {
    use pb::item::Kind as K;
    use pb::playlist_item::Kind as P;
    let kind = match i.kind.clone().ok_or_else(|| bad("an item without a kind"))? {
        K::Presentation(p) => P::Presentation(p),
        K::Media(x) => P::Media(x),
        K::Placeholder(n) => P::Placeholder(n),
        K::Cue(n) => P::Cue(n),
        K::StageNote(t) => P::StageNote(t),
        K::Laptop(n) => P::Laptop(n),
    };
    if i.duration_seconds.is_some_and(|seconds| seconds > 24 * 60 * 60) {
        return Err(bad("an invalid planned duration"));
    }
    let placement = i.placement.as_ref().map(|p| {
        let position = match pb::PlanPosition::try_from(p.position) {
            Ok(pb::PlanPosition::Before) => m::PlanPosition::Before,
            Ok(pb::PlanPosition::After) => m::PlanPosition::After,
            _ => return Err(bad("a placement without Before or After")),
        };
        if p.anchor_item_id.trim().is_empty() || p.anchor_item_id == i.id || p.anchor_item_id.len() > 128 ||
            p.slide_index.is_some_and(|index| index >= 10_000) {
            return Err(bad("an invalid placement reference"));
        }
        Ok(m::PlanPlacement { anchor_item_id: p.anchor_item_id.clone(), position, slide_index: p.slide_index })
    }).transpose()?;
    let clarification = i.clarification.as_ref().map(|c| {
        let question = c.question.trim();
        let answer = c.answer.trim();
        if question.is_empty() || question.chars().count() > 1000 || answer.chars().count() > 2000 {
            return Err(bad("an invalid clarification"));
        }
        Ok(m::PlanClarification { question: question.to_owned(), answer: answer.to_owned() })
    }).transpose()?;
    if i.sequence_id.len() > 128 || i.sequence_id.chars().any(char::is_control) {
        return Err(bad("Invalid presentation sequence."));
    }
    if !matches!(i.library_category.as_str(), "" | "Song" | "Liturgi" | "Ayat" | "PPT" | "Media" | "Teks rundown") ||
        i.planning_title.trim().chars().count() > 160 {
        return Err(bad("an invalid rundown category or title"));
    }
    if !i.sung_language.is_empty() && (!matches!(i.library_category.as_str(), "Song" | "SING")
        || !matches!(i.sung_language.as_str(), "id" | "en" | "zh")) {
        return Err(bad("invalid singing language"));
    }
    if !i.liturgy_text.is_empty() && (i.library_category != "Liturgi" || i.liturgy_text.chars().count() > 20000) {
        return Err(bad("invalid liturgy text"));
    }
    let (speaker, topic) = (i.speaker.trim(), i.topic.trim());
    if [speaker, topic].iter().any(|v| v.chars().count() > 160 || v.chars().any(char::is_control)) {
        return Err(bad("Use up to 160 characters for the speaker name and the title."));
    }
    Ok(m::Item {
        id, kind: convert::playlist_item_back(&kind)?, operator_note: i.operator_note.clone(),
        plan: m::PlanItemDetails { duration_seconds: i.duration_seconds, placement, clarification, sequence_id: i.sequence_id.clone(),
            library_category: i.library_category.clone(), planning_title: i.planning_title.trim().to_owned(),
            liturgy_text: i.liturgy_text.trim().to_owned(), sung_language: i.sung_language.clone(),
            speaker: speaker.to_owned(), topic: topic.to_owned() },
    })
}

pub fn segment_media(m: &m::SegmentMedia) -> pb::SegmentMedia {
    let frame = |v: m::OverlayFrame| Some(pb::OverlayFrame {
        x: v.x, y: v.y, width: v.width, height: v.height,
    });
    let positions = |values: &[m::OverlayPlacement]| values.iter().map(|p| pb::OverlayPlacement {
        screen_id: p.screen_id.clone(), frame: frame(p.frame),
    }).collect();
    pb::SegmentMedia {
        advance: m.advance, repeat: m.repeat, seconds: m.seconds,
        music_tracks: m.music_tracks.clone(), music_volume_percent: m.music_volume_percent,
        play_music_once: m.play_music_once, background_path: m.background_path.clone(),
        stage_timer_seconds: m.stage_timer_seconds,
        music_shuffle: m.music_shuffle, music_crossfade_ms: m.music_crossfade_ms,
        music_titles: m.music_titles.iter().map(|(k, v)| (k.clone(), v.clone())).collect(),
        countdown: m.countdown.as_ref().map(|v| pb::SegmentCountdown {
            seconds: v.seconds, positions: positions(&v.positions), frame: frame(v.frame),
            label: v.label.clone(), font: v.font.clone(), bold: v.bold,
            color_rgb: v.color_rgb, backing: v.backing,
            target_minute: v.target_minute, finish_text: v.finish_text.clone(),
            follow_service_start: v.follow_service_start,
        }),
        logo: m.logo.as_ref().map(|v| pb::SegmentLogo {
            path: v.path.clone(), positions: positions(&v.positions), frame: frame(v.frame),
            opacity_percent: v.opacity_percent,
        }),
    }
}

pub fn segment_media_back(m: &pb::SegmentMedia) -> Result<m::SegmentMedia, pb::Error> {
    let bad = |message| error(ErrorCode::BadRequest, message);
    let frame = |f: Option<pb::OverlayFrame>| {
        let f = f.ok_or_else(|| bad("Missing overlay position."))?;
        if !(100..=10_000).contains(&f.width) || !(100..=10_000).contains(&f.height)
            || f.x > 10_000 - f.width || f.y > 10_000 - f.height
        {
            return Err(bad("Invalid overlay position or output."));
        }
        Ok(m::OverlayFrame { x: f.x, y: f.y, width: f.width, height: f.height })
    };
    let positions = |values: &[pb::OverlayPlacement]| {
        let mut seen = HashSet::new();
        if values.len() > 64 { return Err(bad("Too many overlay outputs.")); }
        values.iter().map(|v| {
            if v.screen_id.is_empty() || v.screen_id.len() > 256 || !seen.insert(&v.screen_id) {
                return Err(bad("Invalid or duplicate overlay output."));
            }
            Ok(m::OverlayPlacement { screen_id: v.screen_id.clone(), frame: frame(v.frame)? })
        }).collect::<Result<Vec<_>, _>>()
    };
    if m.music_volume_percent.is_some_and(|v| v > 100) || m.seconds > 86400
        || m.music_tracks.len() > 256
        || m.music_tracks.iter().any(|t| !m::is_soundtrack(t) && !m::is_music_link(t) || t.len() > 32_768)
        || m.music_crossfade_ms.is_some_and(|ms| ms > 20_000)
        || m.music_titles.iter().any(|(track, title)| !m.music_tracks.contains(track)
            || title.chars().count() > 300 || title.chars().any(char::is_control))
        || !m.background_path.is_empty() && !m::is_video(&m.background_path) && !m::is_picture(&m.background_path)
            && !m::is_camera(&m.background_path)
            && !crate::convert::made(&crate::convert::renew(&m.background_path))
    {
        return Err(bad("Invalid segment duration or music."));
    }
    if m.stage_timer_seconds.is_some_and(|seconds| !(1..=86_400).contains(&seconds)) {
        return Err(bad("Enter a Stage timer length from 1 second to 24 hours."));
    }
    let countdown = m.countdown.as_ref().map(|v| {
        if !(1..=86400).contains(&v.seconds) || v.label.chars().count() > 120
            || v.font.len() > 256 || v.color_rgb > 0xffffff
            || v.target_minute.is_some_and(|minute| minute >= 1440) || v.finish_text.chars().count() > 120
            || v.label.chars().chain(v.font.chars()).chain(v.finish_text.chars()).any(char::is_control)
        {
            return Err(bad("Invalid countdown text, color or duration."));
        }
        Ok(m::SegmentCountdown {
            seconds: v.seconds, positions: positions(&v.positions)?, frame: frame(v.frame)?,
            label: v.label.trim().to_owned(), font: v.font.clone(), bold: v.bold,
            color_rgb: v.color_rgb, backing: v.backing,
            target_minute: v.target_minute, finish_text: v.finish_text.clone(),
            follow_service_start: v.follow_service_start,
        })
    }).transpose()?;
    let logo = m.logo.as_ref().map(|v| {
        if v.opacity_percent > 100 || !m::is_picture(&v.path) {
            return Err(bad("Select a picture for the segment logo."));
        }
        Ok(m::SegmentLogo {
            path: v.path.clone(), positions: positions(&v.positions)?, frame: frame(v.frame)?,
            opacity_percent: v.opacity_percent,
        })
    }).transpose()?;
    Ok(m::SegmentMedia {
        advance: m.advance, repeat: m.repeat, seconds: m.seconds,
        music_tracks: m.music_tracks.clone(), music_volume_percent: m.music_volume_percent,
        play_music_once: m.play_music_once, background_path: crate::convert::renew(&m.background_path),
        stage_timer_seconds: m.stage_timer_seconds, countdown, logo,
        music_shuffle: m.music_shuffle, music_crossfade_ms: m.music_crossfade_ms,
        music_titles: m.music_titles.iter().map(|(k, v)| (k.clone(), v.trim().to_owned())).collect(),
    })
}


pub fn template(e: &Entry<m::Template>) -> pb::Template {
    let t = &e.doc;
    pb::Template {
        id: t.id.clone(),
        name: t.name.clone(),
        revision: e.revision,
        segments: t
            .segments
            .iter()
            .map(|s| pb::Segment { id: s.id.clone(), name: s.name.clone(), receives: receives(s.receives), media: s.media.as_ref().map(segment_media), items: s.items.iter().map(|i| item(i, false)).collect(), from_template: false })
            .collect(),
    }
}

fn template_back(t: &pb::Template, id: String) -> Result<m::Template, pb::Error> {
    let mut seen = HashSet::from([id.clone()]);
    let mut segments = Vec::new();
    for s in &t.segments {
        let sid = fresh(&s.id, &mut seen);
        let items = s.items.iter().map(|i| item_back(i, fresh(&i.id, &mut seen))).collect::<Result<_, _>>()?;
        segments.push(m::Segment { id: sid, name: s.name.trim().to_owned(), receives: receives_back(s.receives), media: s.media.as_ref().map(segment_media_back).transpose()?, items });
    }
    Ok(m::Template { id, name: t.name.trim().to_owned(), segments })
}

impl Library {
    pub fn template(&self, id: &str) -> Option<&Entry<m::Template>> {
        self.templates.iter().find(|e| e.doc.id == id)
    }

    pub fn rundown(&self, id: &str) -> Option<&Entry<m::Rundown>> {
        self.rundowns.iter().find(|e| e.doc.id == id)
    }

    /// The newest recovery point: its rundown and card, and the page that was on air.
    pub fn last_on_air(&self) -> Option<(&str, &str, &m::ResumePoint)> {
        self.rundowns.iter().map(|e| &e.doc)
            .filter_map(|r| Some((r.id.as_str(), r.progress.item.as_deref()?, r.progress.resume.as_ref()?)))
            .max_by_key(|(.., page)| page.confirmed_ms)
    }

    /// Rundowns not archived and dated `from` ("2026-12-20") or later.
    pub fn upcoming_rundowns<'a>(&'a self, from: &'a str) -> impl Iterator<Item = &'a Entry<m::Rundown>> {
        self.rundowns.iter().filter(move |e| !e.doc.archived && e.doc.date.as_str() >= from)
    }

    fn template_of(&self, r: &m::Rundown) -> Option<&m::Template> {
        self.template(r.template_id.as_deref()?).map(|e| &*e.doc)
    }

    /// The active card's segment, including locked items from the template.
    pub fn segment_for_item(&self, id: &str, item: &str) -> Option<(&m::RundownSegment, Vec<&m::Item>)> {
        let r = &self.rundown(id)?.doc;
        let t = self.template_of(r);
        r.segments.iter().find_map(|s| {
            let middle = m::template_segment(t, &s.id).into_iter().flat_map(|v| &v.items);
            let items = s.before.iter().chain(middle).chain(&s.after);
            items.clone().any(|i| i.id == item).then(|| (s, items.collect()))
        })
    }

    /// Rundown `id`'s items in playing order across its segments, both levels.
    pub fn rundown_items(&self, id: &str) -> Option<Vec<m::Item>> {
        let r = &self.rundown(id)?.doc;
        Some(r.items(self.template_of(r)).into_iter().map(|(i, _)| i.clone()).collect())
    }

    /// Keep the latest local plans at the moment the imported content goes
    /// live. These objects were not replaced, so their revisions stay valid.
    pub fn retain_plans_from(&mut self, current: &Self) {
        self.removed_plans = current.removed_plans.clone();
        self.templates = current.templates.clone();
        self.rundowns = current.rundowns.clone();
    }

    pub fn rundown_ids(&self) -> impl Iterator<Item = &str> {
        self.rundowns.iter().map(|e| e.doc.id.as_str())
    }

    /// Borrow links without cloning slide layouts or flattening every template into every service.
    pub fn plan_presentation_ids(&self) -> impl Iterator<Item = &str> {
        let template = self.templates.iter().flat_map(|e| &e.doc.segments).flat_map(|s| &s.items);
        let service = self.rundowns.iter().filter(|e| !e.doc.archived)
            .flat_map(|e| &e.doc.segments).flat_map(|s| s.before.iter().chain(&s.after));
        service.chain(template).filter_map(|i| match &i.kind {
            m::PlaylistItem::Presentation { presentation_id, .. } => presentation_id.as_deref(),
            _ => None,
        })
    }

    pub fn templates(&self) -> Vec<pb::Template> {
        self.templates.iter().map(template).collect()
    }

    pub fn rundowns(&self) -> Vec<pb::Rundown> {
        self.rundowns.iter().map(|e| self.rundown_pb(e)).collect()
    }

    /// A rundown as clients see it: each segment with its template-level items in place.
    pub fn rundown_pb(&self, e: &Entry<m::Rundown>) -> pb::Rundown {
        let r = &e.doc;
        let t = self.template_of(r);
        let segments = r
            .segments
            .iter()
            .map(|s| {
                let ts = m::template_segment(t, &s.id);
                let items = s.before.iter().map(|i| item(i, false)).chain(ts.into_iter().flat_map(|t| &t.items).map(|i| item(i, true))).chain(s.after.iter().map(|i| item(i, false))).collect();
                pb::Segment { id: s.id.clone(), name: s.name.clone(), receives: receives(s.receives), media: s.media.as_ref().map(segment_media), items, from_template: ts.is_some() }
            })
            .collect();
        pb::Rundown {
            id: r.id.clone(),
            name: r.name.clone(),
            date: r.date.clone(),
            template_id: r.template_id.clone().unwrap_or_default(),
            revision: e.revision,
            segments,
            archived: r.archived,
            progress: Some(pb::RundownProgress { resume: r.progress.resume.as_ref().map(crate::convert::resume), item_id: r.progress.item.clone().unwrap_or_default(), done: r.progress.done.clone(), run: r.progress.run.max(1), skipped: r.progress.skipped.clone() }),
            start_minute: r.start_minute,
            target_end_minute: r.target_end_minute,
            delete_requested_by: r.delete_requested_by.clone(),
        }
    }

    /// The live show's position, done marks and run for rundown `id`: no revision, no event (telemetry
    /// carries them). False when nothing changed or there is no such rundown.
    pub fn set_progress(&mut self, id: &str, progress: &m::Progress) -> bool {
        let Some(at) = self.rundowns.iter().position(|e| e.doc.id == id) else { return false };
        if self.rundowns[at].doc.progress == *progress {
            return false;
        }
        let mut list = (*self.rundowns).clone();
        let mut doc = (*list[at].doc).clone();
        doc.progress = progress.clone();
        list[at].doc = Arc::new(doc);
        self.rundowns = Arc::new(list);
        true
    }

    /// Only the last service actually on air can be recovered. Retiring a
    /// checkpoint leaves each service's history and document revision intact.
    pub fn clear_other_checkpoints(&mut self, keep: Option<&str>) -> Vec<String> {
        let mut changed = Vec::new();
        for i in 0..self.rundowns.len() {
            let doc = &self.rundowns[i].doc;
            if doc.progress.resume.is_some() && Some(doc.id.as_str()) != keep {
                changed.push(doc.id.clone());
                Arc::make_mut(&mut Arc::make_mut(&mut self.rundowns)[i].doc).progress.resume = None;
            }
        }
        changed
    }

    fn changed_rundown(&self, id: &str) -> pb::event::Kind {
        let e = self.rundown(id);
        pb::event::Kind::RundownChanged(pb::RundownChanged { id: id.to_owned(), revision: e.map_or(0, |e| e.revision), rundown: e.map(|e| self.rundown_pb(e)) })
    }

    /// A take can advance the service while the writer is committing an edit.
    /// Progress belongs to Live, independently of the document's revision.
    pub fn follow_progress(&mut self, current: &Self, id: &str, events: &mut [pb::event::Kind]) {
        if let Some(r) = current.rundown(id)
            && self.set_progress(id, &r.doc.progress)
        {
            for event in events {
                if matches!(event, pb::event::Kind::RundownChanged(e) if e.id == id) {
                    *event = self.changed_rundown(id);
                }
            }
        }
    }

    fn bind_items<'a, 'b>(&self, items: impl Iterator<Item = &'a mut m::Item>, previous: impl Iterator<Item = &'b m::Item> + Clone) -> Result<(), pb::Error> {
        for card in items {
            if !bind_source(card, |id| self.presentation(id).map(|p| &*p.doc)) {
                // Let the operator fix an old broken link without first fixing every other card.
                if !previous.clone().any(|old| old.id == card.id && old.kind == card.kind) {
                    return Err(bad("Select an item from the Library."));
                }
                continue;
            }
            if !card.plan.sung_language.is_empty() && card.plan.library_category != "Song"
                || !card.plan.liturgy_text.is_empty() && card.plan.library_category != "Liturgi" {
                return Err(bad("Check the card details for this library category."));
            }
            if let m::PlaylistItem::Presentation { presentation_id, slide_range: Some(range), .. } = &card.kind
                && !range.slide_order.is_empty()
            {
                let source = presentation_id.as_ref().and_then(|id| self.presentation(id))
                    .ok_or_else(|| bad("Select a presentation from the Library."))?;
                let mut available: HashSet<_> = source.doc.groups.iter().flat_map(|g| &g.slides).map(|s| &s.id).collect();
                if card.plan.library_category != "PPT" || !range.verses.is_empty() || range.slide_order.len() > 10_000 ||
                    range.slide_order.iter().any(|id| !available.remove(id)) &&
                        !previous.clone().any(|old| old.id == card.id && old.kind == card.kind)
                {
                    return Err(bad("Check the slide order for this presentation."));
                }
            }
            if let m::PlaylistItem::Presentation { presentation_id, slide_range: Some(range), .. } = &card.kind
                && !range.verses.is_empty()
            {
                let source = presentation_id.as_ref().and_then(|id| self.presentation(id))
                    .ok_or_else(|| bad("The Bible passage is no longer in the Library."))?;
                engine::bible::paginate(source.doc.clone(), Some(range)).map_err(bad)?;
            }
        }
        Ok(())
    }

    pub fn apply_template(&mut self, e: &pb::EditTemplate) -> Result<Applied, pb::Error> {
        use pb::edit_template::Change;
        let at = self.templates.iter().position(|t| t.doc.id == e.id && !e.id.is_empty());
        let current = at.map_or(0, |i| self.templates[i].revision);
        if e.base_revision != current {
            return Err(stale("template", &e.id, e.base_revision, current));
        }
        let id = if e.id.is_empty() { crate::new_id() } else { e.id.clone() };
        if self.rundown(&id).is_some() {
            return Err(bad("A rundown already uses this ID."));
        }
        let revision = current.max(self.removed_plans.get(id.as_str()).copied().unwrap_or(0)) + 1;
        let mut templates = (*self.templates).clone();
        // rundowns made from it show its items: they change with it
        let users: Vec<String> = self.rundowns.iter().filter(|r| r.doc.template_id.as_deref() == Some(&id)).map(|r| r.doc.id.clone()).collect();
        match e.change.as_ref().ok_or_else(|| bad("an edit without a change"))? {
            Change::Replace(t) => {
                let mut doc = template_back(t, id.clone())?;
                self.bind_items(doc.segments.iter_mut().flat_map(|s| &mut s.items),
                    self.template(&id).into_iter().flat_map(|e| &e.doc.segments).flat_map(|s| &s.items))?;
                let entry = Entry { revision, doc: Arc::new(doc) };
                match at {
                    Some(i) => templates[i] = entry,
                    None => templates.push(entry),
                }
                if at.is_none() { self.removed_plans.remove(id.as_str()); }
                self.bump_rundowns(&users, |_| {});
            }
            Change::Delete(_) => {
                let i = at.ok_or_else(|| error(ErrorCode::NotFound, format!("no template {}", e.id)))?;
                let gone = templates.remove(i).doc;
                self.removed_plans.insert(Arc::from(id.as_str()), revision);
                // its rundowns keep what they showed, as their own items
                self.bump_rundowns(&users, |r| {
                    for s in &mut r.segments {
                        if let Some(ts) = m::template_segment(Some(&gone), &s.id) {
                            s.after.splice(0..0, ts.items.iter().cloned());
                        }
                    }
                    r.template_id = None;
                });
            }
        }
        self.templates = Arc::new(templates);
        let t = self.template(&id).map(template);
        let mut events = vec![pb::event::Kind::TemplateChanged(pb::TemplateChanged { id: id.clone(), revision, template: t })];
        events.extend(users.iter().map(|r| self.changed_rundown(r)));
        Ok((events, pb::Done { revision, id, ..Default::default() }))
    }

    /// Rundowns `ids` changed by `f`, each one revision on.
    fn bump_rundowns(&mut self, ids: &[String], f: impl Fn(&mut m::Rundown)) {
        if ids.is_empty() {
            return;
        }
        let mut list = (*self.rundowns).clone();
        for e in list.iter_mut().filter(|e| ids.contains(&e.doc.id)) {
            let mut doc = (*e.doc).clone();
            f(&mut doc);
            *e = Entry { revision: e.revision + 1, doc: Arc::new(doc) };
        }
        self.rundowns = Arc::new(list);
    }

    pub fn apply_rundown(&mut self, e: &pb::EditRundown) -> Result<Applied, pb::Error> {
        use pb::edit_rundown::Change;
        let at = self.rundowns.iter().position(|r| r.doc.id == e.id && !e.id.is_empty());
        let current = at.map_or(0, |i| self.rundowns[i].revision);
        if e.base_revision != current {
            return Err(stale("rundown", &e.id, e.base_revision, current));
        }
        let id = if e.id.is_empty() { crate::new_id() } else { e.id.clone() };
        if self.template(&id).is_some() {
            return Err(bad("A template already uses this ID."));
        }
        let revision = current.max(self.removed_plans.get(id.as_str()).copied().unwrap_or(0)) + 1;
        let mut list = (*self.rundowns).clone();
        let doc = match e.change.as_ref().ok_or_else(|| bad("an edit without a change"))? {
            Change::Delete(_) => {
                list.remove(at.ok_or_else(|| error(ErrorCode::NotFound, format!("no rundown {}", e.id)))?);
                self.removed_plans.insert(Arc::from(id.as_str()), revision);
                None
            }
            Change::Create(n) => {
                if at.is_some() {
                    return Err(bad(format!("rundown {id} exists")));
                }
                let t = self.template(&n.template_id).ok_or_else(|| error(ErrorCode::NotFound, format!("no template {}", n.template_id)))?;
                let name = if n.name.trim().is_empty() { t.doc.name.clone() } else { n.name.trim().to_owned() };
                Some(m::Rundown {
                    id: id.clone(),
                    name,
                    date: n.date.clone(),
                    start_minute: clock_minute(n.start_minute)?,
                    target_end_minute: clock_minute(n.target_end_minute)?,
                    template_id: Some(t.doc.id.clone()),
                    segments: t.doc.segments.iter().map(|s| m::RundownSegment { id: s.id.clone(), name: s.name.clone(), receives: s.receives, media: s.media.clone(), ..Default::default() }).collect(),
                    archived: false,
                    progress: m::Progress { run: 1, ..Default::default() },
                    ..Default::default()
                })
            }
            Change::Replace(r) => {
                let (template_id, progress) = match at {
                    Some(i) => (self.rundowns[i].doc.template_id.clone(), self.rundowns[i].doc.progress.clone()),
                    None => (Some(r.template_id.clone()).filter(|t| self.template(t).is_some()), m::Progress { run: 1, ..Default::default() }),
                };
                let template = template_id.as_deref().and_then(|t| self.template(t)).map(|e| &*e.doc);
                Some(m::Rundown {
                    id: id.clone(),
                    name: r.name.trim().to_owned(),
                    date: r.date.clone(),
                    start_minute: clock_minute(r.start_minute)?,
                    target_end_minute: clock_minute(r.target_end_minute)?,
                    segments: segments_back(&r.segments, template)?,
                    template_id,
                    // Preserve historical imports. Archiving and restoring are not editor actions.
                    archived: at.is_some_and(|i| self.rundowns[i].doc.archived),
                    progress,
                    delete_requested_by: r.delete_requested_by.trim().to_owned(),
                })
            }
        };
        if let Some(mut doc) = doc {
            // One schedule, including services made from a template. Never
            // inherit an older service's time from a copied or offline draft.
            for segment in &mut doc.segments {
                if let Some(timer) = segment.media.as_mut().and_then(|v| v.countdown.as_mut())
                    && timer.follow_service_start
                {
                    timer.target_minute = doc.start_minute;
                }
            }
            self.bind_items(doc.segments.iter_mut().flat_map(|s| s.before.iter_mut().chain(&mut s.after)),
                self.rundown(&id).into_iter().flat_map(|e| &e.doc.segments).flat_map(|s| s.before.iter().chain(&s.after)))?;
            if at.is_none() { self.removed_plans.remove(id.as_str()); }
            let entry = Entry { revision, doc: Arc::new(doc) };
            match at {
                Some(i) => list[i] = entry,
                None => list.push(entry),
            }
        }
        self.rundowns = Arc::new(list);
        Ok((vec![self.changed_rundown(&id)], pb::Done { revision, id, ..Default::default() }))
    }
}

/// A rundown's segments as sent back: its own items before and after the template's, which must
/// come back as they are, in one block (they change only in the template).
fn segments_back(segments: &[pb::Segment], template: Option<&m::Template>) -> Result<Vec<m::RundownSegment>, pb::Error> {
    let template_ids: HashSet<&str> = template.into_iter().flat_map(|t| &t.segments).flat_map(|s| &s.items).map(|i| i.id.as_str()).collect();
    let mut seen: HashSet<String> = template_ids.iter().map(|s| s.to_string()).collect();
    let mut out = Vec::new();
    for s in segments {
        let ts = m::template_segment(template, &s.id).map_or(&[][..], |t| &t.items[..]);
        let from_template = |i: &pb::Item| i.level == pb::ItemLevel::Template as i32 || template_ids.contains(i.id.as_str());
        let start = s.items.iter().position(from_template).unwrap_or(s.items.len());
        let n = s.items.iter().filter(|i| from_template(i)).count();
        let block = &s.items[start..start + n];
        let same = n == ts.len() && block.iter().zip(ts).all(|(a, b)| a.id == b.id && item_back(a, b.id.clone()).is_ok_and(|a| a == *b));
        if !same {
            return Err(error(ErrorCode::Rejected, format!("the template's items in {} change only in the template", s.name)));
        }
        let mut own = |items: &[pb::Item]| items.iter().map(|i| item_back(i, fresh(&i.id, &mut seen))).collect::<Result<Vec<_>, _>>();
        // without template items in the segment, every own item goes after (nothing to be before)
        let (before, after) = if n == 0 { (Vec::new(), own(&s.items)?) } else { (own(&s.items[..start])?, own(&s.items[start + n..])?) };
        out.push(m::RundownSegment { id: fresh(&s.id, &mut seen), name: s.name.trim().to_owned(), receives: receives_back(s.receives), media: s.media.as_ref().map(segment_media_back).transpose()?, before, after });
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn service_and_template_cards_bind_to_their_library_source() {
        use pb::item::Kind;
        let mut model = m::Library::default();
        let mut items = vec![];
        let mut expected = vec![];
        for (key, library) in [("song", "SING"), ("reading", "Ayat"), ("prayer", "Liturgi"),
            ("text", "Teks rundown"), ("slides", "ppt"), ("canva", "Others"), ("powerpoint", "Song")] {
            let mut p = m::Presentation { id: key.into(), library: library.into(), ..Default::default() };
            if key == "reading" {
                p.bible_reference = Some("Yohanes 3:16 TB".into());
                p.library = "PPT".into();
            }
            if matches!(key, "canva" | "powerpoint") {
                p.deck = Some(m::DeckImport {
                    file: key.into(), pictures: if key == "canva" { m::DeckPictures::Canva } else { m::DeckPictures::Renderer },
                    editable_source: false, original_id: String::new(), missing_fonts: vec![], overflow_pages: vec![], review_pages: vec![],
                });
            }
            model.presentations.push(p);
            items.push(pb::Item { id: key.into(), kind: Some(Kind::Presentation(pb::PresentationItem {
                presentation_id: Some(key.into()), ..Default::default()
            })), ..Default::default() });
            expected.push(match key { "song" => "Song", "canva" | "powerpoint" | "slides" => "PPT", _ => library });
        }
        for path in ["poster.jpg", "news.mp4"] {
            items.push(pb::Item { id: path.into(), library_category: "PPT".into(), kind: Some(Kind::Media(pb::MediaItem {
                path: path.into(), standalone: true, ..Default::default()
            })), ..Default::default() });
            expected.push("Media");
        }
        let mut lib = Library::from_model(&model);
        for key in ["canva", "powerpoint", "slides"] {
            assert_eq!(lib.presentation(key).unwrap().doc.library, "PPT");
        }
        let wrong_shelf = convert::presentation(model.presentations.iter().find(|p| p.id == "powerpoint").unwrap());
        lib.apply_presentation(&pb::EditPresentation {
            id: "powerpoint".into(), base_revision: 1, ops: vec![pb::PresentationOp {
                op: Some(pb::presentation_op::Op::Replace(wrong_shelf)),
            }], ..Default::default()
        }).unwrap();
        assert_eq!(lib.presentation("powerpoint").unwrap().doc.library, "PPT");
        let mut group = pb::Segment { id: "block".into(), items, ..Default::default() };
        let save = |lib: &mut Library, group: &pb::Segment| lib.apply_rundown(&pb::EditRundown {
            change: Some(pb::edit_rundown::Change::Replace(pb::Rundown { segments: vec![group.clone()], ..Default::default() })),
            ..Default::default()
        });
        let categories = |s: &pb::Segment| s.items.iter().map(|i| i.library_category.clone()).collect::<Vec<_>>();
        save(&mut lib, &group).unwrap();
        assert_eq!(categories(&lib.rundowns()[0].segments[0]), expected);
        lib.apply_template(&pb::EditTemplate {
            change: Some(pb::edit_template::Change::Replace(pb::Template { segments: vec![group.clone()], ..Default::default() })),
            ..Default::default()
        }).unwrap();
        assert_eq!(categories(&lib.templates()[0].segments[0]), expected);
        let mut legacy = (*lib.rundowns[0].doc).clone();
        for s in &mut legacy.segments {
            for card in s.before.iter_mut().chain(&mut s.after) { card.plan.library_category.clear(); }
        }
        model.rundowns.push(legacy);
        assert_eq!(categories(&Library::from_model(&model).rundowns()[0].segments[0]), expected);
        // Unsupported files disappear from the media shelf, so they cannot become cards.
        group.items[0].kind = Some(Kind::Media(pb::MediaItem {
            path: "deck.pptx".into(), standalone: true, ..Default::default()
        }));
        assert!(save(&mut lib, &group).is_err());
        let first = &mut group.items[0];
        first.library_category = "PPT".into();
        first.kind = Some(Kind::Presentation(pb::PresentationItem { presentation_id: Some("gone".into()), ..Default::default() }));
        assert!(save(&mut lib, &group).is_err());
        group.items[0].kind = Some(Kind::Presentation(pb::PresentationItem {
            presentation_id: Some("canva-p0123456789abcdef0123456789abcdef".into()), ..Default::default()
        }));
        save(&mut lib, &group).unwrap();
    }

    #[test]
    fn a_take_during_a_save_is_in_both_the_snapshot_and_the_change_event() {
        let mut live = Library::from_model(&m::Library {
            rundowns: vec![m::Rundown { id: "am".into(), name: "Original".into(), ..Default::default() }],
            ..Default::default()
        });
        let mut next = live.clone();
        let mut edit = next.rundown_pb(next.rundown("am").unwrap());
        edit.name = "Saved".into();
        let (mut events, done) = next.apply_rundown(&pb::EditRundown {
            id: edit.id.clone(), base_revision: edit.revision,
            change: Some(pb::edit_rundown::Change::Replace(edit)), ..Default::default()
        }).unwrap();
        let progress = m::Progress { item: Some("c".into()), run: 3, ..Default::default() };
        live.set_progress("am", &progress);
        assert_eq!(live.rundown("am").unwrap().doc.name, "Original");
        next.follow_progress(&live, "am", &mut events);
        let saved = next.rundown("am").unwrap();
        assert_eq!(saved.revision, done.revision);
        assert_eq!(saved.doc.name, "Saved");
        assert_eq!(saved.doc.progress, progress);
        assert_eq!(events, vec![next.changed_rundown("am")]);
    }

    #[test]
    fn segment_layers_copy_from_a_template_and_remain_independent_per_service() {
        let frame = pb::OverlayFrame { x: 7100, y: 7900, width: 2400, height: 1600 };
        let settings = pb::SegmentMedia {
            advance: Some(true), repeat: true, seconds: 10, stage_timer_seconds: Some(1800),
            music_tracks: vec!["opening.wav".into(), "respite.flac".into()],
            music_volume_percent: Some(0), background_path: "backdrop.mov".into(),
            countdown: Some(pb::SegmentCountdown {
                seconds: 900, label: "Mulai dalam".into(), finish_text: "Selamat datang".into(),
                color_rgb: 0xf9af00, font: "Noto Sans".into(), bold: true, backing: true,
                target_minute: Some(0), follow_service_start: false, frame: Some(frame),
                positions: vec![pb::OverlayPlacement { screen_id: "led".into(), frame: Some(frame) }],
            }),
            logo: Some(pb::SegmentLogo {
                path: "church.png".into(), opacity_percent: 80,
                frame: Some(pb::OverlayFrame { y: 500, ..frame }), ..Default::default()
            }),
            ..Default::default()
        };
        let mut lib = Library::from_model(&m::Library::default());
        let (_, template_id) = lib.apply_template(&pb::EditTemplate {
            change: Some(pb::edit_template::Change::Replace(pb::Template {
                name: "Sunday".into(), segments: vec![pb::Segment {
                    name: "Closing".into(), media: Some(settings.clone()), ..Default::default()
                }], ..Default::default()
            })), ..Default::default()
        }).unwrap();
        let (_, done) = lib.apply_rundown(&pb::EditRundown {
            change: Some(pb::edit_rundown::Change::Create(pb::NewRundown {
                template_id: template_id.id.clone(), ..Default::default()
            })), ..Default::default()
        }).unwrap();
        let get = |lib: &Library| lib.rundown_pb(lib.rundown(&done.id).unwrap());
        let mut service = get(&lib);
        assert_eq!(service.segments[0].media.as_ref(), Some(&settings));
        let mut custom = settings.clone();
        for seconds in [0, 86_401] {
            custom.stage_timer_seconds = Some(seconds);
            assert!(segment_media_back(&custom).is_err());
        }
        custom.stage_timer_seconds = Some(2400);
        custom.advance = Some(false);
        custom.countdown = None;
        service.segments[0].media = Some(custom.clone());
        let change = pb::EditRundown {
            id: done.id.clone(), base_revision: service.revision,
            change: Some(pb::edit_rundown::Change::Replace(service)), ..Default::default()
        };
        lib.apply_rundown(&change).unwrap();
        assert!(lib.apply_rundown(&change).is_err(), "a stale editor cannot overwrite a new revision");
        assert_eq!(get(&lib).segments[0].media.as_ref(), Some(&custom));
        assert_eq!(template(lib.template(&template_id.id).unwrap()).segments[0].media.as_ref(), Some(&settings));
    }

    #[test]
    fn scheduled_countdown_follows_each_service_and_never_changes_a_fixed_clock() {
        let mut lib = Library::from_model(&m::Library::default());
        let segment = |follow| pb::Segment {
            media: Some(pb::SegmentMedia { countdown: Some(pb::SegmentCountdown {
                seconds: 900, target_minute: Some(485), follow_service_start: follow,
                frame: Some(pb::OverlayFrame { x: 6000, y: 7600, width: 2600, height: 1600 }),
                ..Default::default()
            }), ..Default::default() }), ..Default::default()
        };
        let (_, template) = lib.apply_template(&pb::EditTemplate {
            change: Some(pb::edit_template::Change::Replace(pb::Template {
                name: "Sunday".into(), segments: vec![segment(true), segment(false)], ..Default::default()
            })), ..Default::default()
        }).unwrap();
        let mut create = |start| lib.apply_rundown(&pb::EditRundown {
            change: Some(pb::edit_rundown::Change::Create(pb::NewRundown {
                template_id: template.id.clone(), start_minute: start, ..Default::default()
            })), ..Default::default()
        }).unwrap().1.id;
        let first = create(Some(480));
        let other = create(Some(600));
        let pending = create(None);
        let read = |l: &Library, id: &str| l.rundown_pb(l.rundown(id).unwrap());
        let target = |r: &pb::Rundown, n: usize| r.segments[n].media.as_ref().unwrap().countdown.as_ref().unwrap().target_minute;
        assert_eq!(target(&read(&lib, &pending), 0), None);
        let mut r = read(&lib, &first);
        assert_eq!(target(&r, 0), Some(480));
        r.start_minute = Some(510);
        lib.apply_rundown(&pb::EditRundown {
            id: first.clone(), base_revision: r.revision, change: Some(pb::edit_rundown::Change::Replace(r)), ..Default::default()
        }).unwrap();
        assert_eq!(target(&read(&lib, &first), 0), Some(510));
        assert_eq!(target(&read(&lib, &first), 1), Some(485));
        assert_eq!(target(&read(&lib, &other), 0), Some(600));
    }

    #[test]
    fn segment_validation_rejects_invalid_files_clocks_and_screen_geometry() {
        let placement = pb::OverlayPlacement {
            screen_id: "screen".into(),
            frame: Some(pb::OverlayFrame { x: 100, y: 100, width: 500, height: 600 }),
        };
        let valid = pb::SegmentMedia {
            countdown: Some(pb::SegmentCountdown {
                frame: placement.frame, seconds: 900, positions: vec![placement.clone()], ..Default::default()
            }), ..Default::default()
        };
        assert!(segment_media_back(&valid).is_ok());
        for modify in [
            (|v: &mut pb::SegmentMedia| v.music_tracks.push("picture.jpg".into())) as fn(&mut pb::SegmentMedia),
            |v| v.music_volume_percent = Some(101),
            |v| v.background_path = "soundtrack.mp3".into(),
            |v| v.countdown.as_mut().unwrap().target_minute = Some(1440),
            |v| v.countdown.as_mut().unwrap().frame.as_mut().unwrap().x = u32::MAX,
            |v| v.countdown.as_mut().unwrap().seconds = 0,
            |v| v.countdown.as_mut().unwrap().finish_text = "end\nnext".into(),
            |v| v.countdown.as_mut().unwrap().positions[0].frame = None,
            |v| { let p = &mut v.countdown.as_mut().unwrap().positions; p.push(p[0].clone()); },
        ] {
            let mut bad = valid.clone();
            modify(&mut bad);
            assert_eq!(segment_media_back(&bad).unwrap_err().code, ErrorCode::BadRequest as i32);
        }
    }

    #[test]
    fn plan_details_round_trip_with_zero_values_and_validate_invalid_inputs() {
        let card = pb::Item {
            id: "media".into(),
            level: pb::ItemLevel::Rundown as i32,
            kind: Some(pb::item::Kind::Placeholder("Video".into())),
            duration_seconds: Some(0),
            placement: Some(pb::PlanPlacement {
                anchor_item_id: "announcements".into(),
                position: pb::PlanPosition::After as i32,
                slide_index: Some(0),
            }),
            clarification: Some(pb::PlanClarification {
                question: "Which video?".into(),
                answer: "The revised video.".into(),
            }),
            library_category: "Media".into(),
            planning_title: "Announcement video".into(),
            ..Default::default()
        };
        let source = pb::Rundown {
            name: "Sunday".into(),
            start_minute: Some(0),
            target_end_minute: Some(65),
            delete_requested_by: "Dewi".into(),
            segments: vec![pb::Segment { items: vec![card.clone()], ..Default::default() }],
            ..Default::default()
        };
        let mut lib = Library::from_model(&m::Library::default());
        let edit = |r| pb::EditRundown { change: Some(pb::edit_rundown::Change::Replace(r)), ..Default::default() };
        let (_, done) = lib.apply_rundown(&edit(source.clone())).unwrap();
        let confirmed = lib.rundown_pb(lib.rundown(&done.id).unwrap());
        assert_eq!(confirmed.start_minute, source.start_minute);
        assert_eq!(confirmed.target_end_minute, source.target_end_minute);
        assert_eq!(confirmed.delete_requested_by, "Dewi");
        let (_, kept) = lib.apply_rundown(&pb::EditRundown {
            id: done.id.clone(),
            base_revision: done.revision,
            change: Some(pb::edit_rundown::Change::Replace(pb::Rundown { delete_requested_by: String::new(), ..confirmed.clone() })),
            ..Default::default()
        }).unwrap();
        assert!(lib.rundown_pb(lib.rundown(&kept.id).unwrap()).delete_requested_by.is_empty());
        assert_eq!(confirmed.segments[0].items[0], card);
        assert!(lib.apply_rundown(&edit(pb::Rundown { start_minute: Some(24 * 60), ..source })).is_err());
        let mut song = pb::Item { library_category: "Song".into(), sung_language: "en".into(), ..card.clone() };
        assert_eq!(item_back(&song, "song".into()).unwrap().plan.sung_language, "en");
        song.sung_language = "other".into();
        assert!(item_back(&song, "song".into()).is_err());
        let mut reading = pb::Item { liturgy_text: "Pemimpin: Damai\nJemaat: Amin".into(), ..card.clone() };
        assert!(item_back(&reading, "reading".into()).is_err());
        reading.library_category = "Liturgi".into();
        assert_eq!(item_back(&reading, "reading".into()).unwrap().plan.liturgy_text, reading.liturgy_text);
        reading.liturgy_text = "a".repeat(20001);
        assert!(item_back(&reading, "reading".into()).is_err());
        let talk = pb::Item { library_category: "PPT".into(), speaker: " Pdt. Yohanes ".into(), topic: "Hidup dalam kasih".into(), ..card.clone() };
        let saved = item_back(&talk, "talk".into()).unwrap().plan;
        assert_eq!((saved.speaker.as_str(), saved.topic.as_str()), ("Pdt. Yohanes", "Hidup dalam kasih"));
        assert!(item_back(&pb::Item { topic: "a".repeat(161), ..talk.clone() }, "talk".into()).is_err());
        assert!(item_back(&pb::Item { speaker: "Pdt.\nYohanes".into(), ..talk }, "talk".into()).is_err());
        assert!(item_back(&pb::Item { duration_seconds: Some(86_401), ..card }, "media".into()).is_err());
    }

    // Template-level items are locked in a rundown (owner, 2026-12-11); deleting the template loses
    // no item of its rundowns.
    #[test]
    fn template_items_are_locked_in_rundowns_and_kept_when_the_template_goes() {
        let cue = |id: &str| m::Item { id: id.into(), kind: m::PlaylistItem::Cue { name: id.into() }, operator_note: String::new(), plan: Default::default() };
        let mut lib = Library::from_model(&m::Library {
            templates: vec![m::Template { id: "t".into(), name: "Ibadah Minggu".into(), segments: vec![m::Segment { id: "pre".into(), name: "Pre-service".into(), items: vec![cue("loop"), cue("video")], ..Default::default() }] }],
            ..Default::default()
        });
        let (_, done) = lib.apply_rundown(&pb::EditRundown { base_revision: 0, change: Some(pb::edit_rundown::Change::Create(pb::NewRundown { template_id: "t".into(), date: "2026-12-14".into(), ..Default::default() })), ..Default::default() }).unwrap();
        let get = |lib: &Library| lib.rundown_pb(lib.rundown(&done.id).unwrap());
        let replace = |lib: &mut Library, r: pb::Rundown| lib.apply_rundown(&pb::EditRundown { id: r.id.clone(), base_revision: r.revision, change: Some(pb::edit_rundown::Change::Replace(r)), ..Default::default() });
        let ids = |r: &pb::Rundown| r.segments[0].items.iter().map(|i| (i.id.clone(), i.level)).collect::<Vec<_>>();
        let own = |name: &str| pb::Item { id: name.into(), kind: Some(pb::item::Kind::Cue(name.into())), ..Default::default() };

        // own items before and after the template's are kept where they are
        let mut r = get(&lib);
        assert_eq!(ids(&r), [("loop".into(), 1), ("video".into(), 1)]);
        r.segments[0].items.insert(0, own("welcome"));
        let mut note = own("note");
        note.operator_note = "Show after the blood donation slide.".into();
        r.segments[0].items.push(note);
        replace(&mut lib, r).unwrap();
        let r = get(&lib);
        assert_eq!(ids(&r), [("welcome".into(), 0), ("loop".into(), 1), ("video".into(), 1), ("note".into(), 0)]);
        assert_eq!(r.segments[0].items[3].operator_note, "Show after the blood donation slide.");

        // a template item changed, removed, moved apart or into another place: refused
        let refused = |lib: &mut Library, f: &dyn Fn(&mut pb::Rundown)| {
            let mut r = get(lib);
            f(&mut r);
            replace(lib, r).unwrap_err().code
        };
        let rejected = ErrorCode::Rejected as i32;
        assert_eq!(refused(&mut lib, &|r| r.segments[0].items[1].kind = Some(pb::item::Kind::Cue("other".into()))), rejected);
        assert_eq!(refused(&mut lib, &|r| { r.segments[0].items.remove(2); }), rejected);
        assert_eq!(refused(&mut lib, &|r| r.segments[0].items.swap(2, 3)), rejected);
        assert_eq!(refused(&mut lib, &|r| { let mut i = r.segments[0].items.remove(1); i.level = 0; r.segments[0].items.push(i) }), rejected);
        assert_eq!(get(&lib).revision, 2, "nothing changed");

        // the template goes: its items stay in the rundown, now the rundown's own, in the same order
        let t = lib.templates().remove(0);
        lib.apply_template(&pb::EditTemplate { id: "t".into(), base_revision: t.revision, change: Some(pb::edit_template::Change::Delete(pb::Empty {})) }).unwrap();
        let r = get(&lib);
        assert_eq!(ids(&r), [("welcome".into(), 0), ("loop".into(), 0), ("video".into(), 0), ("note".into(), 0)]);
        assert_eq!(r.template_id, "");
    }
}
