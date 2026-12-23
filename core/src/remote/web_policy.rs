//! Per-command authorization for an explicitly granted browser operator.
//! The local API behind this relay also serves native clients and trusted automation.

use api::pb;
use std::collections::{HashMap, HashSet};

// A Web operator may permute a returned deck. Do not accept substitute
// source files, video paths, notes, actions or new slide IDs from the client.
fn deck_content(doc: &pb::Presentation) -> Option<[u8; 32]> {
    use prost::Message;
    use sha2::{Digest, Sha256};
    if doc.groups.len() != 1 || doc.deck.is_none() { return None; }
    let mut value = doc.clone();
    let info = value.deck.as_mut()?;
    info.review_pages.clear();
    info.overflow_pages.clear();
    for font in &mut info.missing_fonts { font.slides.clear(); }
    let slides = &mut value.groups[0].slides;
    for slide in slides.iter_mut() {
        if slide.label.len() <= 8 && slide.label.bytes().all(|c| c.is_ascii_digit() || c == b'.') {
            slide.label.clear();
        }
    }
    slides.sort_unstable_by(|a, b| a.id.cmp(&b.id));
    Some(Sha256::digest(value.encode_to_vec()).into())
}

#[derive(Default)]
pub struct Paths {
    paths: HashSet<String>,
    page_stills: HashSet<String>,
    checkable: HashSet<String>,
    editable_decks: HashSet<String>,
    canva_decks: HashSet<String>,
    speaker_decks: HashSet<String>,
    contents: HashMap<String, [u8; 32]>,
    importing: Option<u64>,
}

impl Paths {
    fn remember(&mut self, path: &str) {
        if !path.is_empty() && self.paths.len() < 16_384 {
            self.paths.insert(path.to_owned());
        }
    }

    fn allowed(&self, path: &str) -> bool {
        path.is_empty() || self.paths.contains(path) || api::convert::made(path)
    }

    /// A background made in the browser uses only pictures this booth published to it.
    fn valid_background(&self, recipe: &str) -> bool {
        crate::backgrounds::files(recipe).is_some_and(|files| files.iter().all(|path| self.paths.contains(path)))
    }

    pub fn begin_import(&mut self, request: u64) {
        self.importing = Some(request);
    }

    // Generated PDF/PPT pages are not media shelf assets. A monitor may
    // preview a full page returned by the booth, never the source file or
    // a path supplied by the browser. Keep this grant out of RenderOutput.
    pub fn observe_monitor(&mut self, message: &pb::ServerMessage) {
        use pb::{response::Result, server_message::Msg};
        let Some(Msg::Response(response)) = &message.msg else { return };
        match &response.result {
            Some(Result::MediaShelf(_)) => self.observe(message),
            Some(Result::Presentation(doc)) => {
                let Some(p) = &doc.presentation else { return };
                if p.library != "PPT" { return; }
                for slide in p.groups.iter().flat_map(|group| &group.slides) {
                    let element = match slide.elements.as_slice() {
                        [one] => one,
                        [image, movie] if p.deck.as_ref().is_some_and(|d| d.pictures() == pb::DeckPictures::Canva)
                            && matches!(movie.kind, Some(pb::element::Kind::Video(_))) => image,
                        _ => continue,
                    };
                    let Some(pb::element::Kind::Image(image)) = &element.kind else { continue };
                    let [width, height] = slide.size.as_slice() else { continue };
                    if image.opacity > 0.0 && !image.path.is_empty()
                        && image.rect.as_slice() == [0.0, 0.0, *width, *height]
                        && self.page_stills.len() < 16_384
                    {
                        self.page_stills.insert(image.path.clone());
                    }
                }
            }
            _ => {}
        }
    }

    pub fn observe(&mut self, message: &pb::ServerMessage) {
        use pb::{event::Kind, response::Result, server_message::Msg};
        match message.msg.as_ref() {
            Some(Msg::Snapshot(s)) => {
                self.checkable.clear();
                self.editable_decks.clear();
                self.canva_decks.clear();
                self.speaker_decks.clear();
                self.speaker_decks.extend(s.presentations.iter().filter(|p| p.library == "PPT").map(|p| p.id.clone()));
                self.contents.clear();
                for n in &s.playlists {
                    self.playlist(n);
                }
                for t in &s.templates {
                    self.segments(&t.segments);
                }
                for r in &s.rundowns {
                    self.checkable.insert(r.id.clone());
                    self.segments(&r.segments);
                }
            }
            Some(Msg::Event(e)) => match &e.kind {
                Some(Kind::PresentationChanged(p)) => {
                    if p.summary.as_ref().is_some_and(|s| s.library == "PPT") {
                        self.speaker_decks.insert(p.id.clone());
                    } else {
                        self.speaker_decks.remove(&p.id);
                    }
                }
                Some(Kind::PresentationRemoved(p)) => {
                    self.speaker_decks.remove(&p.id);
                    self.editable_decks.remove(&p.id);
                    self.canva_decks.remove(&p.id);
                    self.contents.remove(&p.id);
                }
                Some(Kind::RundownChanged(r)) => {
                    if let Some(r) = &r.rundown {
                        self.checkable.insert(r.id.clone());
                        self.segments(&r.segments);
                    } else {
                        self.checkable.remove(&r.id);
                    }
                }
                Some(Kind::TemplateChanged(t)) => {
                    if let Some(t) = &t.template {
                        self.segments(&t.segments);
                    }
                }
                _ => {}
            },
            Some(Msg::Response(r)) if self.importing == Some(r.id) => {
                self.importing = None;
                match &r.result {
                    Some(Result::Done(done)) => self.remember(&done.id),
                    Some(Result::DeckImported(deck)) => {
                        self.speaker_decks.insert(deck.presentation_id.clone());
                        if deck.canva_pages > 0 { self.canva_decks.insert(deck.presentation_id.clone()); }
                    }
                    _ => {}
                }
            }
            Some(Msg::Response(r)) => match &r.result {
                Some(Result::Playlists(p)) => {
                    for n in &p.items {
                        self.playlist(n);
                    }
                }
                Some(Result::MediaShelf(m)) => {
                    for asset in m.assets.iter().chain(&m.music) {
                        if !asset.missing {
                            self.remember(&asset.path);
                        }
                    }
                }
                Some(Result::Presentation(d)) => {
                    if let Some(p) = &d.presentation {
                        self.presentation(p);
                    }
                }
                Some(Result::Looks(list)) => {
                    for look in &list.looks { self.look(look); }
                    for bg in &list.backgrounds { self.remember(&bg.path); }
                    for layout in &list.stage_layouts { self.stage(layout); }
                }
                Some(Result::DisplayPresets(d)) => {
                    for bg in &d.backgrounds { self.remember(&bg.path); }
                    for preset in d.presets.iter().chain(d.versions.iter().filter_map(|v| v.preset.as_ref())) {
                        self.preset(preset);
                    }
                }
                _ => {}
            },
            _ => {}
        }
    }

    fn playlist(&mut self, node: &pb::PlaylistNode) {
        self.checkable.insert(node.id.clone());
        for item in &node.items {
            match &item.kind {
                Some(pb::playlist_item::Kind::Media(m)) => {
                    self.remember(&m.path);
                    if let Some(preset) = &m.display_override { self.preset(preset); }
                }
                Some(pb::playlist_item::Kind::Presentation(p)) => {
                    self.remember_presentation_item(p)
                }
                _ => {}
            }
        }
        for n in &node.children {
            self.playlist(n);
        }
    }

    fn segments(&mut self, segments: &[pb::Segment]) {
        for s in segments {
            if let Some(media) = &s.media {
                self.remember(&media.background_path);
                for track in &media.music_tracks { self.remember(track); }
                if let Some(logo) = &media.logo {
                    self.remember(&logo.path);
                }
            }
            for i in &s.items {
                match &i.kind {
                    Some(pb::item::Kind::Media(m)) => {
                    self.remember(&m.path);
                    if let Some(preset) = &m.display_override { self.preset(preset); }
                }
                    Some(pb::item::Kind::Presentation(p)) => self.remember_presentation_item(p),
                    _ => {}
                }
            }
        }
    }

    fn remember_presentation_item(&mut self, p: &pb::PresentationItem) {
        self.remember(&p.path);
        self.remember(p.background_path.as_deref().unwrap_or(""));
        if let Some(preset) = &p.display_override {
            self.preset(preset);
        }
    }

    fn preset(&mut self, preset: &pb::DisplayPreset) {
        if let Some(look) = &preset.look { self.look(look); }
        if let Some(stage) = &preset.stage { self.stage(stage); }
    }

    fn look(&mut self, look: &pb::LookInfo) {
        self.remember(&look.background);
        for s in &look.screens {
            if let Some(d) = &s.design {
                self.remember(&d.background_path);
                if let Some(art) = &d.picture_overlay { self.slide(art); }
            }
            if let Some(slide) = &s.template { self.slide(slide); }
        }
    }

    fn stage(&mut self, stage: &pb::StageLayoutInfo) {
        for stage_item in stage.elements.iter().chain(stage.screens.iter().flat_map(|s| &s.elements)) {
            if let Some(element) = &stage_item.element { self.element(element); }
        }
    }

    fn presentation(&mut self, presentation: &pb::Presentation) {
        if let Some(content) = deck_content(presentation) {
            self.contents.insert(presentation.id.clone(), content);
        }
        if presentation.library == "PPT" {
            self.speaker_decks.insert(presentation.id.clone());
        } else {
            self.speaker_decks.remove(&presentation.id);
        }
        if presentation.deck.as_ref().is_some_and(|d| d.pictures() == pb::DeckPictures::Canva) {
            self.canva_decks.insert(presentation.id.clone());
        }
        if presentation.deck.as_ref().is_some_and(|d| d.editable_source) {
            self.editable_decks.insert(presentation.id.clone());
        }
        for g in &presentation.groups {
            for slide in &g.slides {
                self.slide(slide);
            }
        }
    }

    fn slide(&mut self, slide: &pb::Slide) {
        for path in &slide.pptx_audio { self.remember(path); }
        for element in &slide.elements {
            self.element(element);
        }
        for action in &slide.actions {
            if let Some(pb::action::Kind::Media(media)) = &action.kind {
                self.remember(&media.path);
            }
        }
    }

    fn element(&mut self, element: &pb::Element) {
        match &element.kind {
            Some(pb::element::Kind::Image(i)) => self.remember(&i.path),
            Some(pb::element::Kind::Video(v)) => self.remember(&v.path),
            _ => {}
        }
    }

    fn valid_element(&self, e: &pb::Element) -> bool {
        use pb::element::Kind;
        match e.kind.as_ref() {
            Some(Kind::Image(i)) => !i.path.is_empty() && self.allowed(&i.path),
            Some(Kind::Video(v)) => !v.path.is_empty() && self.allowed(&v.path),
            Some(Kind::Text(_) | Kind::Shape(_)) => true,
            None => false,
        }
    }

    fn valid_slide(&self, slide: &pb::Slide) -> bool {
        slide.pptx_audio.iter().all(|p| !p.is_empty() && self.allowed(p))
            && slide
            .elements
            .iter()
            .all(|element| self.valid_element(element))
            && slide
                .actions
                .iter()
                .all(|action| match action.kind.as_ref() {
                    Some(pb::action::Kind::Media(m)) => !m.path.is_empty() && self.allowed(&m.path),
                    Some(pb::action::Kind::Other(_)) | None => false,
                    _ => true,
                })
    }

    fn valid_preset(&self, preset: &pb::DisplayPreset) -> bool {
        preset.look.as_ref().is_none_or(|look| {
            self.allowed(&look.background)
                && look
                    .screens
                    .iter()
                    .all(|s| s.template.as_ref().is_none_or(|sl| self.valid_slide(sl))
                        && s.design.as_ref().is_none_or(|d| self.allowed(&d.background_path)
                            && d.picture_overlay.as_ref().is_none_or(|art| self.valid_slide(art))))
        }) && preset.stage.as_ref().is_none_or(|stage| {
            stage.elements.iter().chain(stage.screens.iter().flat_map(|s| &s.elements))
                .all(|s| s.element.as_ref().is_none_or(|e| self.valid_element(e)))
        })
    }

    fn valid_item(&self, p: &pb::PresentationItem) -> bool {
        self.allowed(&p.path)
            && self.allowed(p.background_path.as_deref().unwrap_or(""))
            && p.display_override
                .as_ref()
                .is_none_or(|p| self.valid_preset(p))
    }

    fn valid_layers(&self, m: &pb::SegmentMedia) -> bool {
        m.music_tracks.iter().all(|path| engine::model::is_music_link(path) || self.allowed(path)) && self.allowed(&m.background_path)
            && m.logo.as_ref().is_none_or(|l| self.allowed(&l.path))
    }

    fn valid_segments(&self, segments: &[pb::Segment]) -> bool {
        segments.iter().all(|s| {
            s.media.as_ref().is_none_or(|m| self.valid_layers(m)) && s.items.iter().all(|i| match i.kind.as_ref() {
                Some(pb::item::Kind::Presentation(p)) => self.valid_item(p),
                Some(pb::item::Kind::Media(m)) => !m.path.is_empty() && self.allowed(&m.path)
                    && m.display_override.as_ref().is_none_or(|p| self.valid_preset(p)),
                None => false,
                _ => true,
            })
        })
    }

    pub fn prepare(&self, body: &mut pb::request::Body, operating: bool) -> bool {
        if !self.allows(body, operating) {
            return false;
        }
        // Even a manual visual check from a browser must yield to the booth.
        if let pb::request::Body::CheckPlaylist(check) = body {
            check.background = true;
        }
        true
    }

    fn allows(&self, body: &pb::request::Body, operating: bool) -> bool {
        use pb::{edit_rundown, edit_template, presentation_op::Op, request::Body};
        match body {
            Body::ListPresentations(_)
            | Body::GetPresentation(_)
            | Body::GetPlaylists(_)
            | Body::ListBibles(_)
            | Body::LookupScripture(_)
            | Body::SearchScripture(_)
            | Body::SearchLibrary(_)
            | Body::GetLooks(_)
            | Body::GetSuggestions(_)
            | Body::ListMedia(_)
            | Body::GetPlanSync(_)
            | Body::ListPlanAttachments(_) => true,
            Body::GetHealth(h) => !h.program_return || operating,
            Body::TestSignal(_) => false,
            Body::GetDisplayPresets(p) => p.history_for.is_empty()
                || operating && p.history_for.len() <= 512,
            Body::MediaPoster(p) => {
                if !operating && !p.motion && !p.preserve_alpha && p.start_ms == 0
                    && p.end_ms.is_none() && self.page_stills.contains(&p.path)
                {
                    return true;
                }
                // One second of silent, low-resolution trim frames for the
                // active operator. Monitors retain their still-only access.
                !p.path.is_empty() && self.allowed(&p.path) && (!p.motion || (
                    operating && !p.preserve_alpha && crate::videos::is_video(&p.path)
                    && matches!(p.end_ms.and_then(|end| end.checked_sub(p.start_ms)), Some(1..=1000))
                ))
            }
            Body::RenderOutput(p) => p.slide.as_ref().is_some_and(|slide| self.valid_slide(slide))
                && p.next.as_ref().is_none_or(|slide| self.valid_slide(slide))
                && p.next_preset.as_ref().is_none_or(|preset| self.valid_preset(preset))
                && p.preset.as_ref().is_none_or(|preset| self.valid_preset(preset))
                && p.segment.as_ref().is_none_or(|m| self.valid_layers(m))
                && p.background_sample.as_ref().is_none_or(|sample| self.allowed(&sample.path))
                && self.allowed(&p.background_path),
            _ if !operating => false,
            // Resolve only IDs published to this controller. The browser cannot
            // supply a path or ask for a check on a different document.
            Body::CheckPlaylist(c) | Body::CheckRundownFiles(c) => {
                !c.playlist_id.is_empty() && self.checkable.contains(&c.playlist_id)
            }
            Body::Live(c) => c.cmd.is_some(),
            Body::ImportMedia(m) => self.importing.is_none() && crate::import::drive::valid_media(m),
            Body::ImportPlanAttachment(_) => self.importing.is_none(),
            Body::DeckPhone(r) => r.presentation_id.is_empty() || self.speaker_decks.contains(&r.presentation_id),
            Body::GetDeckPage(request) => self.importing.is_none() && request.page > 0
                && request.changes.as_ref().is_some_and(|d| d.path.is_empty() && d.library == "PPT"
                    && d.source_revision > 0 && d.drive_url.is_empty() && d.canva_url.is_empty() && !d.refresh_canva
                    && d.moves.is_empty() && d.inserts.is_empty() && d.removals.is_empty() && d.edit_card.is_none()
                    && (d.edit_base == 0 || d.edit_base <= d.source_revision) && self.editable_decks.contains(&d.source_id)),
            Body::ImportDeck(d) if !d.drive_url.is_empty() => self.importing.is_none()
                && crate::import::drive::valid(d),
            Body::ImportDeck(d) if d.refresh_canva => self.importing.is_none()
                && self.canva_decks.contains(&d.source_id) && crate::import::CanvaSync::valid(d),
            Body::ImportDeck(d) if !d.canva_url.is_empty() => self.importing.is_none()
                && crate::import::canva::valid_request(d),
            Body::ImportDeck(d) => self.importing.is_none() && d.path.is_empty()
                && !d.source_id.is_empty() && self.editable_decks.contains(&d.source_id)
                && (d.edit_base == 0 && d.styles.is_empty() && d.page_edits.is_empty() && d.inserts.is_empty() && d.removals.is_empty() && d.edit_card.is_none()
                    || d.edit_base > 0 && d.edit_base <= d.source_revision)
                && d.library == "PPT",
            Body::GetUsage(_)
            | Body::MakeScripture(_)
            | Body::ProposeSong(_)
            | Body::FitSavedLyrics(_)
            | Body::CheckLyrics(_)
            | Body::RenameDisplayPreset(_)
            | Body::DuplicateDisplayPreset(_) => true,
            Body::InspectMusicLink(r) => engine::model::is_music_link(&r.url),
            Body::FontSamples(r) => r.fonts.len() <= 32,
            Body::RenderBackground(b) => (b.recipe.is_empty() || self.valid_background(&b.recipe))
                && b.card.as_ref().is_none_or(|card| self.allows(&Body::RenderOutput(card.clone()), operating)),
            Body::EditBackground(b) => b.delete || self.valid_background(&b.recipe),
            Body::FitText(f) => f.verse.as_ref().is_some_and(|s| self.valid_slide(s))
                && f.preset.as_ref().is_some_and(|p| self.valid_preset(p)),
            Body::EditDisplayPreset(edit) => {
                edit.preset.as_ref().is_some_and(|p| self.valid_preset(p))
            }
            Body::EditRundown(edit) => match &edit.change {
                Some(edit_rundown::Change::Replace(r)) => self.valid_segments(&r.segments),
                Some(edit_rundown::Change::Delete(_) | edit_rundown::Change::Create(_)) => true,
                None => false,
            },
            Body::EditTemplate(edit) => match &edit.change {
                Some(edit_template::Change::Replace(t)) => self.valid_segments(&t.segments),
                Some(edit_template::Change::Delete(_)) => true,
                None => false,
            },
            Body::EditPresentation(edit) => {
                !edit.ops.is_empty()
                    && edit.ops.iter().all(|op| match op.op.as_ref() {
                        Some(Op::Replace(p)) => {
                            if p.deck.is_some() {
                                return edit.id == p.id && edit.ops.len() == 1 && edit.protect_live_lyrics
                                    && self.contents.get(&p.id).is_some_and(|hash| deck_content(p).as_ref() == Some(hash));
                            }
                            p.groups
                                    .iter()
                                    .all(|g| g.slides.iter().all(|s| self.valid_slide(s)))
                        }
                        Some(Op::SetSlideElements(s)) => {
                            s.elements.iter().all(|e| self.valid_element(e))
                        }
                        Some(Op::SetReference(_)) | None => false,
                        _ => true,
                    })
            }
            // File import, machine settings, service management and host diagnostics are local actions.
            _ => false,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use pb::request::Body;

    #[test]
    fn a_booth_deck_can_only_be_reordered_with_its_original_contents() {
        let mut policy = Paths::default();
        let mut deck = pb::Presentation {
            id: "pdf".into(), deck: Some(Default::default()),
            groups: vec![pb::Group { slides: ["a", "b"].map(|id| pb::Slide {
                id: id.into(), ..Default::default()
            }).to_vec(), ..Default::default() }], ..Default::default()
        };
        let reorder = |p| Body::EditPresentation(pb::EditPresentation {
            id: "pdf".into(), protect_live_lyrics: true,
            ops: vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::Replace(p)) }],
            ..Default::default()
        });
        policy.presentation(&deck);
        deck.groups[0].slides.reverse();
        assert!(policy.prepare(&mut reorder(deck.clone()), true));
        assert!(!policy.prepare(&mut reorder(deck.clone()), false));
        deck.groups[0].slides[0].id = "substitute".into();
        assert!(!policy.prepare(&mut reorder(deck), true));
    }

    #[test]
    fn public_deck_and_pairing_need_an_operator_and_never_accept_a_local_path() {
        let mut policy = Paths::default();
        let mut phone = Body::DeckPhone(pb::DeckPhone { token: "visit".into(), ..Default::default() });
        assert!(!policy.prepare(&mut phone, false));
        assert!(policy.prepare(&mut phone, true));
        let mut address = Body::DeckPhone(pb::DeckPhone {
            presentation_id: "mydeck".into(), ..Default::default()
        });
        let mut refresh = Body::ImportDeck(pb::ImportDeck {
            source_id: "mydeck".into(), refresh_canva: true, library: "PPT".into(), ..Default::default()
        });
        for request in [&mut address, &mut refresh] {
            assert!(!policy.prepare(request, true));
        }
        policy.presentation(&pb::Presentation { id: "mydeck".into(), library: "PPT".into(), ..Default::default() });
        assert!(policy.prepare(&mut address, true));
        assert!(!policy.prepare(&mut refresh, true));
        policy.presentation(&pb::Presentation { id: "mydeck".into(), library: "Song".into(), ..Default::default() });
        assert!(!policy.prepare(&mut address, true));
        policy.presentation(&pb::Presentation {
            id: "mydeck".into(), library: "PPT".into(),
            deck: Some(pb::DeckImport { pictures: pb::DeckPictures::Canva as i32, ..Default::default() }),
            ..Default::default()
        });
        for request in [&mut address, &mut refresh] {
            assert!(!policy.prepare(request, false));
            assert!(policy.prepare(request, true));
        }
        let import = |url: &str, path: &str| Body::ImportDeck(pb::ImportDeck {
            library: "PPT".into(), canva_url: url.into(), path: path.into(), ..Default::default()
        });
        let media = |path: &str| Body::ImportMedia(pb::ImportMedia {
            path: path.into(), drive_url: "https://drive.google.com/file/d/0123456789/view".into(),
            drive_kind: "video".into(), ..Default::default()
        });
        assert!(!policy.prepare(&mut media(""), false));
        assert!(!policy.prepare(&mut media("local.mp4"), true));
        assert!(policy.prepare(&mut media(""), true));
        // A Web upload for the library names one staged file at the gateway, never a path.
        let upload = |name: &str, path: &str| Body::ImportMedia(pb::ImportMedia {
            upload: name.into(), path: path.into(), background: true, ..Default::default()
        });
        let staged = "0123456789abcdef0123456789abcdef";
        assert!(!policy.prepare(&mut upload(staged, ""), false));
        assert!(policy.prepare(&mut upload(staged, ""), true));
        assert!(!policy.prepare(&mut upload(staged, "local.png"), true));
        assert!(!policy.prepare(&mut upload("../../settings.json", ""), true));
        let url = "https://canva.link/public";
        assert!(!policy.prepare(&mut import(url, ""), false));
        assert!(policy.prepare(&mut import(url, ""), true));
        assert!(!policy.prepare(&mut import(url, "/other.pdf"), true));
        assert!(!policy.prepare(&mut import("https://www.canva.com/design/a/b/edit", ""), true));
        policy.begin_import(4);
        assert!(!policy.prepare(&mut import(url, ""), true));
        policy.observe(&pb::ServerMessage {
            msg: Some(pb::server_message::Msg::Response(pb::Response {
                id: 4,
                result: Some(pb::response::Result::DeckImported(pb::DeckImported {
                    presentation_id: "new-card".into(), canva_pages: 37, ..Default::default()
                })),
            })),
        });
        let mut link = Body::DeckPhone(pb::DeckPhone {
            presentation_id: "new-card".into(), ..Default::default()
        });
        assert!(policy.prepare(&mut link, true));
    }

    #[test]
    fn program_images_require_an_operator_and_signal_tests_stay_local() {
        use pb::request::Body;
        let policy = Paths::default();
        let mut picture = Body::GetHealth(pb::GetHealth { program_return: true, ..Default::default() });
        assert!(policy.prepare(&mut Body::GetHealth(Default::default()), false));
        assert!(!policy.prepare(&mut picture, false));
        assert!(policy.prepare(&mut picture, true));
        assert!(!policy.prepare(&mut Body::TestSignal("stage".into()), true));
    }

    #[test]
    fn only_an_operator_can_request_a_copy_of_a_returned_editable_deck_by_id() {
        let mut policy = Paths::default();
        let request = |path: &str| pb::request::Body::ImportDeck(pb::ImportDeck {
            library: "PPT".into(), source_id: "deck-1234".into(), path: path.into(), ..Default::default()
        });
        assert!(!policy.prepare(&mut request(""), true));
        policy.presentation(&pb::Presentation {
            id: "deck-1234".into(), deck: Some(pb::DeckImport { editable_source: true, ..Default::default() }),
            ..Default::default()
        });
        assert!(policy.prepare(&mut request(""), true));
        assert!(!policy.prepare(&mut request(""), false));
        assert!(!policy.prepare(&mut request("local.pptx"), true));
        let preview = |source: &str, rev, path: &str, moves| pb::request::Body::GetDeckPage(pb::GetDeckPage {
            page: 1, changes: Some(pb::ImportDeck {
                library: "PPT".into(), source_id: source.into(), source_revision: rev,
                path: path.into(), moves, ..Default::default()
            }),
        });
        let page = || preview("deck-1234", 1, "", vec![]);
        assert!(policy.prepare(&mut page(), true));
        assert!(!policy.prepare(&mut page(), false));
        assert!(!policy.prepare(&mut preview("unknown", 1, "", vec![]), true));
        assert!(!policy.prepare(&mut preview("deck-1234", 0, "", vec![]), true));
        assert!(!policy.prepare(&mut preview("deck-1234", 1, "local.pptx", vec![]), true));
        assert!(!policy.prepare(&mut preview("deck-1234", 1, "", vec![Default::default()]), true));
        policy.begin_import(3);
        assert!(!policy.prepare(&mut request(""), true));
        assert!(!policy.prepare(&mut page(), true));
    }

    #[test]
    fn monitoring_only_previews_full_pages_of_a_returned_deck() {
        let mut policy = Paths::default();
        let page = |file: &str, width| pb::Slide {
            size: vec![1920.0, 1080.0],
            elements: vec![pb::Element {
                kind: Some(pb::element::Kind::Image(pb::Image {
                    path: file.into(), opacity: 1.0, rect: vec![0.0, 0.0, width, 1080.0],
                    ..Default::default()
                })),
            }],
            ..Default::default()
        };
        let doc = pb::Presentation {
            library: "PPT".into(),
            deck: Some(pb::DeckImport { file: "original.pdf".into(), ..Default::default() }),
            groups: vec![pb::Group {
                slides: vec![page("page.png", 1920.0), page("logo.png", 120.0)],
                ..Default::default()
            }],
            ..Default::default()
        };
        let message = pb::ServerMessage {
            msg: Some(pb::server_message::Msg::Response(pb::Response {
                result: Some(pb::response::Result::Presentation(pb::PresentationDoc {
                    presentation: Some(doc), ..Default::default()
                })),
                ..Default::default()
            })),
        };
        let still = |path: &str, motion| Body::MediaPoster(pb::MediaPosterRequest {
            path: path.into(), motion, ..Default::default()
        });
        assert!(!policy.allows(&still("page.png", false), false));
        policy.observe_monitor(&message);
        assert!(policy.allows(&still("page.png", false), false));
        assert!(!policy.allows(&still("page.png", true), false));
        assert!(!policy.allowed("page.png"));
        for name in ["logo.png", "original.pdf", "unknown.png"] {
            assert!(!policy.allows(&still(name, false), false));
        }
    }

    #[test]
    fn session_permission_is_separate_from_the_supported_command() {
        let policy = Paths::default();
        let next = Body::Live(pb::LiveCommand {
            expected: None,
            cmd: Some(pb::live_command::Cmd::Next(pb::Empty {})),
        });
        assert!(!policy.allows(&next, false));
        assert!(policy.allows(&next, true));
        assert!(!policy.allows(&Body::GetSetup(pb::GetSetup {}), true));
        assert!(!policy.allows(&Body::NewToken(pb::NewToken {}), true));
    }

    #[test]
    fn browser_checks_follow_visible_rundowns_and_yield_to_live() {
        use pb::{event::Kind, server_message::Msg};
        let mut policy = Paths::default();
        let visible = |id: &str| pb::CheckPlaylist { playlist_id: id.into(), background: false };
        let mut check = Body::CheckPlaylist(visible("Sunday"));
        let mut files = Body::CheckRundownFiles(visible("Sunday"));
        assert!(!policy.prepare(&mut check, true));
        policy.observe(&pb::ServerMessage { msg: Some(Msg::Snapshot(pb::Snapshot {
            rundowns: vec![pb::Rundown { id: "Sunday".into(), ..Default::default() }],
            playlists: vec![pb::PlaylistNode {
                children: vec![pb::PlaylistNode { id: "Set".into(), ..Default::default() }],
                ..Default::default()
            }],
            ..Default::default()
        })) });
        assert!(!policy.prepare(&mut check, false));
        assert!(!policy.prepare(&mut files, false));
        assert!(!policy.prepare(&mut Body::CheckPlaylist(visible("")), true));
        assert!(!policy.prepare(&mut Body::CheckPlaylist(visible("unknown")), true));
        assert!(policy.prepare(&mut Body::CheckPlaylist(visible("Set")), true));
        assert!(policy.prepare(&mut files, true));
        assert!(policy.prepare(&mut check, true));
        assert!(matches!(check, Body::CheckPlaylist(ref c) if c.background));
        let changed = |rundown| pb::ServerMessage { msg: Some(Msg::Event(pb::Event {
            kind: Some(Kind::RundownChanged(pb::RundownChanged { id: "Sunday".into(), rundown, ..Default::default() })),
            ..Default::default()
        })) };
        policy.observe(&changed(None));
        assert!(!policy.prepare(&mut check, true));
        policy.observe(&changed(Some(pb::Rundown { id: "Sunday".into(), ..Default::default() })));
        assert!(policy.prepare(&mut files, true));
    }

    #[test]
    fn picture_and_stage_artwork_share_the_booth_file_policy() {
        let image = |name: &str| pb::Element {
            kind: Some(pb::element::Kind::Image(pb::Image {path: name.to_owned(), ..Default::default()})),
        };
        let artwork = |logo: &str, monitor: &str| pb::DisplayPreset {
            look: Some(pb::LookInfo {
                screens: vec![pb::ScreenLookInfo {
                    design: Some(pb::ScreenDesign {
                        picture_overlay: Some(pb::Slide {elements: vec![image(logo)], ..Default::default()}),
                        ..Default::default()
                    }), ..Default::default()
                }], ..Default::default()
            }),
            stage: Some(pb::StageLayoutInfo {
                screens: vec![pb::StageVariant {
                    elements: vec![pb::StageElementInfo {element: Some(image(monitor)), ..Default::default()}],
                    ..Default::default()
                }], ..Default::default()
            }), ..Default::default()
        };
        let request = |p| Body::EditDisplayPreset(pb::EditDisplayPreset {preset:Some(p), ..Default::default()});
        let mut policy = Paths::default();
        let known = artwork("art.png", "stage.png");
        assert!(!policy.allows(&request(known.clone()), true));
        policy.preset(&known);
        assert!(policy.allows(&request(known.clone()), true));
        assert!(!policy.allows(&request(known), false));
        assert!(!policy.allows(&request(artwork("other.png", "stage.png")), true));
        assert!(!policy.allows(&request(artwork("art.png", "other.png")), true));
        let preview = |next| Body::RenderOutput(pb::RenderOutput {
            slide: Some(pb::Slide::default()),
            next: Some(pb::Slide::default()),
            next_preset: Some(next),
            ..Default::default()
        });
        assert!(policy.allows(&preview(artwork("art.png", "stage.png")), false));
        assert!(!policy.allows(&preview(artwork("other.png", "stage.png")), true));
        assert!(!policy.allows(&preview(artwork("art.png", "other.png")), false));
        let sample = |path: &str| Body::RenderOutput(pb::RenderOutput {
            slide: Some(pb::Slide::default()),
            background_sample: Some(pb::BackgroundSample { path: path.into(), at_ms: 7500 }),
            ..Default::default()
        });
        assert!(!policy.allows(&sample("unknown.mp4"), true));
        // A background is tried with the lyric of a card: the same rules hold for that card.
        let tried = |next| {
            let Body::RenderOutput(card) = preview(next) else { unreachable!() };
            Body::RenderBackground(pb::RenderBackground { path: "latar:laut-tenang".into(), card: Some(card), ..Default::default() })
        };
        assert!(policy.allows(&tried(artwork("art.png", "stage.png")), true));
        assert!(!policy.allows(&tried(artwork("other.png", "stage.png")), true));
        assert!(policy.allows(&sample("art.png"), false));
    }

    #[test]
    fn remote_segment_layers_must_use_known_booth_assets() {
        let mut policy = Paths::default();
        let logo = "images/church.png";
        let track = "music/prelude.flac";
        let asset = |path: &str| pb::MediaAsset { path: path.into(), ..Default::default() };
        let request = |background: &str, music: &str, watermark: &str| {
            Body::EditTemplate(pb::EditTemplate {
                change: Some(pb::edit_template::Change::Replace(pb::Template {
                    segments: vec![pb::Segment {
                        media: Some(pb::SegmentMedia {
                            background_path: background.into(),
                            music_tracks: vec![track.into(), music.into()],
                            logo: Some(pb::SegmentLogo { path: watermark.into(), ..Default::default() }),
                            ..Default::default()
                        }),
                        ..Default::default()
                    }],
                    ..Default::default()
                })),
                ..Default::default()
            })
        };
        assert!(!policy.allows(&request(logo, track, logo), true));
        policy.observe(&pb::ServerMessage {
            msg: Some(pb::server_message::Msg::Response(pb::Response {
                result: Some(pb::response::Result::MediaShelf(pb::MediaShelf {
                    assets: vec![asset(logo)], music: vec![asset(track)], ..Default::default()
                })),
                ..Default::default()
            })),
        });
        assert!(policy.allows(&request(logo, track, logo), true));
        assert!(!policy.allows(&request(logo, "other.wav", logo), true));
        // a YouTube link is streamed, never read from the booth's disk
        assert!(policy.allows(&request(logo, "https://music.youtube.com/watch?v=x", logo), true));
        assert!(!policy.allows(&request(logo, "https://youtube.com.evil.example/x", logo), true));
        let inspect = |url: &str| Body::InspectMusicLink(pb::InspectMusicLink { url: url.into() });
        assert!(policy.allows(&inspect("https://youtu.be/x"), true));
        assert!(!policy.allows(&inspect("https://youtu.be/x"), false));
        assert!(!policy.allows(&inspect("file:///C:/x.mp3"), true));
        assert!(!policy.allows(&request("other.mov", track, logo), true));
        assert!(!policy.allows(&request(logo, track, "other.png"), true));
        assert!(!policy.allows(&request(logo, track, logo), false));
    }

    #[test]
    fn trim_playback_requires_control_and_a_bounded_range_of_a_known_video() {
        let mut policy = Paths::default();
        let video = "media/announcement.mp4";
        let request = |path: &str, end| Body::MediaPoster(pb::MediaPosterRequest {
            path: path.into(), motion: true, start_ms: 3200, end_ms: end, ..Default::default()
        });
        assert!(!policy.allows(&request(video, Some(4200)), true));
        policy.remember(video);
        policy.remember("cover.png");
        assert!(!policy.allows(&request(video, Some(4200)), false));
        assert!(!policy.allows(&request("cover.png", Some(4200)), true));
        for end in [None, Some(3199), Some(3200), Some(4201), Some(u32::MAX)] {
            assert!(!policy.allows(&request(video, end), true));
        }
        assert!(policy.allows(&request(video, Some(4200)), true));
        assert!(policy.allows(&request(video, Some(3201)), true));
        assert!(policy.allows(&Body::MediaPoster(pb::MediaPosterRequest {
            path: video.into(), ..Default::default()
        }), false));
    }

    #[test]
    fn media_paths_in_remote_edits_must_come_from_the_booth() {
        let mut policy = Paths::default();
        let approved = "media/church-announcement.jpg";
        let request = |path: &str| {
            Body::EditRundown(pb::EditRundown {
                change: Some(pb::edit_rundown::Change::Replace(pb::Rundown {
                    segments: vec![pb::Segment {
                        items: vec![pb::Item {
                            kind: Some(pb::item::Kind::Media(pb::MediaItem {
                                path: path.into(),
                                ..Default::default()
                            })),
                            ..Default::default()
                        }],
                        ..Default::default()
                    }],
                    ..Default::default()
                })),
                ..Default::default()
            })
        };
        assert!(!policy.allows(&request(approved), true));
        policy.observe(&pb::ServerMessage {
            msg: Some(pb::server_message::Msg::Response(pb::Response {
                result: Some(pb::response::Result::MediaShelf(pb::MediaShelf {
                    assets: vec![pb::MediaAsset {
                        path: approved.into(),
                        ..Default::default()
                    }],
                    ..Default::default()
                })),
                ..Default::default()
            })),
        });
        assert!(policy.allows(&request(approved), true));
        assert!(!policy.allows(&request(r"C:\private.png"), true));
        assert!(!policy.allows(&request(approved), false));
    }
}
