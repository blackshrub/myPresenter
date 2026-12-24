//! The library as the core holds it: presentations and playlists with per-object revisions, in
//! persistent maps so a snapshot for the API thread is an O(1) clone (see examples/snapshots.rs).
//! The core applies client edits here on its own thread; the API thread only reads snapshots.

use crate::{convert, pb};
use engine::model as m;
use engine::spelling::net as spelling;
use imbl::OrdMap;
use pb::ErrorCode;
use std::sync::Arc;

#[derive(Clone, Debug)]
pub struct Entry<T> {
    pub revision: u64,
    pub doc: Arc<T>,
}

#[derive(Clone, Debug, Default)]
pub struct Library {
    presentations: OrdMap<Arc<str>, Entry<m::Presentation>>,
    // A recreated object must never accept an edit or a Live target issued
    // before its deletion. Only keep the revision, not the deleted content.
    removed_presentations: OrdMap<Arc<str>, u64>,
    pub(crate) removed_plans: OrdMap<Arc<str>, u64>,
    /// Service playlists as a tree (small); revisions per node id.
    playlists: Arc<Vec<m::PlaylistNode>>,
    playlist_revisions: OrdMap<Arc<str>, u64>,
    /// Templates and rundowns (crate::rundown), each with its revision.
    pub(crate) templates: Arc<Vec<Entry<m::Template>>>,
    pub(crate) rundowns: Arc<Vec<Entry<m::Rundown>>>,
    /// Names the UI shows controls for; they change only with a library reload.
    pub screens: Arc<Vec<pb::ScreenInfo>>,
    pub looks: Arc<Vec<String>>,
    pub timers: Arc<Vec<String>>,
    pub stage_layouts: Arc<Vec<String>>,
    /// Audio playlists (read-only): tracks for PlayAudio.
    pub audio_playlists: Arc<Vec<pb::PlaylistNode>>,
}

pub fn error(code: ErrorCode, message: impl Into<String>) -> pb::Error {
    pb::Error { code: code as i32, message: message.into(), ..Default::default() }
}

fn each_node(nodes: &[m::PlaylistNode], f: &mut impl FnMut(&m::PlaylistNode)) {
    for n in nodes {
        f(n);
        each_node(&n.children, f);
    }
}
fn node_mut<'a>(nodes: &'a mut [m::PlaylistNode], id: &str) -> Option<&'a mut m::PlaylistNode> {
    for n in nodes {
        if n.id == id {
            return Some(n);
        }
        if let Some(c) = node_mut(&mut n.children, id) {
            return Some(c);
        }
    }
    None
}

/// Fingerprint only the confirmed slide, including its media and actions.
/// This value remains local to the booth and is never a playback command.
pub fn resume_content(slide: &m::Slide) -> u64 {
    use prost::Message;
    use std::hash::{DefaultHasher, Hasher};
    let mut hash = DefaultHasher::new();
    hash.write(&convert::slide(slide).encode_to_vec());
    hash.finish()
}

// Recover the original shelf from source metadata on older imports too.
// Keep the ID so every existing card and shared link still refers to this entry.
fn catalog(doc: &mut m::Presentation) {
    let shelf = if doc.deck.is_some() { "PPT" }
        else if doc.bible_reference.is_some() { "Ayat" }
        else if !doc.liturgy_screen_id.is_empty() { "Liturgi" }
        else if doc.library.eq_ignore_ascii_case("PPT") { "PPT" }
        else { return };
    if doc.library != shelf { doc.library = shelf.into(); }
}

impl Library {
    pub fn from_model(lib: &m::Library) -> Self {
        let revision = 1;
        let mut playlist_revisions = OrdMap::new();
        each_node(&lib.playlists, &mut |n| {
            playlist_revisions.insert(Arc::from(n.id.as_str()), revision);
        });
        let presentations: OrdMap<Arc<str>, Entry<m::Presentation>> = lib.presentations.iter().map(|p| {
            let mut doc = p.clone();
            catalog(&mut doc);
            (Arc::from(p.id.as_str()), Entry { revision, doc: Arc::new(doc) })
        }).collect();
        let restore = |item: &mut m::Item| {
            // Keep unresolved references visible for the operator to repair.
            let _ = crate::rundown::bind_source(item, |id| presentations.get(id).map(|p| &*p.doc));
        };
        Library {
            removed_presentations: OrdMap::new(),
            removed_plans: OrdMap::new(),
            playlists: Arc::new(lib.playlists.clone()),
            playlist_revisions,
            templates: Arc::new(lib.templates.iter().map(|t| {
                let mut doc = t.clone();
                doc.segments.iter_mut().flat_map(|s| &mut s.items).for_each(restore);
                Entry { revision, doc: Arc::new(doc) }
            }).collect()),
            rundowns: Arc::new(lib.rundowns.iter().map(|r| {
                let mut doc = r.clone();
                doc.segments.iter_mut().flat_map(|s| s.before.iter_mut().chain(&mut s.after)).for_each(restore);
                if let Some(mark) = doc.progress.resume.as_mut() {
                    // Revisions restart at one. Never infer unchanged content
                    // from a matching slide id and a coincidental revision.
                    let current = lib.presentations.iter().find(|p| p.id == mark.presentation_id)
                        .and_then(|p| p.groups.iter().flat_map(|g| &g.slides).find(|s| s.id == mark.slide_id));
                    mark.revision = if current.is_some_and(|s| resume_content(s) == mark.content) { revision } else { 0 };
                }
                Entry { revision, doc: Arc::new(doc) }
            }).collect()),
            presentations,
            screens: Arc::new(lib.screens.iter().map(|s| pb::ScreenInfo {
                id: s.id.clone(), name: s.name.clone(), stage: s.stage, width: s.width, height: s.height, alpha: s.alpha,
            }).collect()),
            looks: Arc::new(lib.looks.iter().filter(|l| !l.archived).map(|l| l.name.clone()).collect()), // archived looks stay out of the pickers
            timers: Arc::new(lib.timers.iter().map(|t| t.name.clone()).collect()),
            stage_layouts: Arc::new(lib.stage_layouts.iter().map(|s| s.name.clone()).collect()),
            audio_playlists: Arc::new(lib.audio_playlists.iter().map(|n| convert::playlist(n, &|_| 0)).collect()),
        }
    }

    /// Prepare an import or restore on the worker. A missing document is also a
    /// deletion: its ID may come back later through an ordinary create request.
    pub fn replacement(lib: &m::Library, previous: &Self) -> Self {
        let mut next = Self::from_model(lib);
        next.lift_revisions(previous.max_revision());
        next.removed_presentations = previous.removed_presentations.clone();
        for (id, old) in &previous.presentations {
            if !next.presentations.contains_key(id) {
                next.removed_presentations.insert(id.clone(), old.revision);
            }
        }
        next.removed_plans = previous.removed_plans.clone();
        for (id, revision) in previous.templates.iter().map(|e| (&e.doc.id, e.revision))
            .chain(previous.rundowns.iter().map(|e| (&e.doc.id, e.revision)))
        {
            next.removed_plans.insert(Arc::from(id.as_str()), revision);
        }
        for id in next.templates.iter().map(|e| &e.doc.id).chain(next.rundowns.iter().map(|e| &e.doc.id)) {
            next.removed_plans.remove(id.as_str());
        }
        next
    }

    /// Give every replacement a revision higher than any cached by clients.
    fn lift_revisions(&mut self, by: u64) {
        self.presentations = self.presentations.iter().map(|(k, e)| (k.clone(), Entry { revision: e.revision + by, doc: e.doc.clone() })).collect();
        self.playlist_revisions = self.playlist_revisions.iter().map(|(k, r)| (k.clone(), r + by)).collect();
        self.templates = Arc::new(self.templates.iter().map(|e| Entry { revision: e.revision + by, doc: e.doc.clone() }).collect());
        self.rundowns = Arc::new(self.rundowns.iter().map(|e| Entry { revision: e.revision + by, doc: e.doc.clone() }).collect());
    }

    fn max_revision(&self) -> u64 {
        let plans = self.templates.iter().map(|e| e.revision).chain(self.rundowns.iter().map(|e| e.revision));
        self.presentations.values().map(|e| e.revision).chain(self.playlist_revisions.values().copied()).chain(plans)
            .chain(self.removed_presentations.values().copied()).chain(self.removed_plans.values().copied())
            .max().unwrap_or(0)
    }

    pub fn presentation(&self, id: &str) -> Option<&Entry<m::Presentation>> {
        self.presentations.get(id)
    }

    pub fn presentations(&self) -> impl Iterator<Item = &Entry<m::Presentation>> {
        self.presentations.values()
    }

    /// The same presentations at the same revisions, known without a look at any of them.
    pub(crate) fn same_presentations(&self, other: &Library) -> bool {
        self.presentations.ptr_eq(&other.presentations)
    }

    // Recheck at the authoritative revision, including imported playlists and
    // template items that need not appear in the current operator's rundown.
    fn references_presentation(&self, id: &str) -> bool {
        fn uses(item: &m::PlaylistItem, id: &str) -> bool {
            matches!(item, m::PlaylistItem::Presentation { presentation_id: Some(p), .. } if p == id)
        }
        fn in_tree(nodes: &[m::PlaylistNode], id: &str) -> bool {
            nodes.iter().any(|p| p.items.iter().any(|i| uses(i, id)) || in_tree(&p.children, id))
        }
        self.templates.iter().flat_map(|t| &t.doc.segments).flat_map(|s| &s.items)
            .chain(self.rundowns.iter().flat_map(|r| &r.doc.segments).flat_map(|s| s.before.iter().chain(&s.after)))
            .any(|item| uses(&item.kind, id)) || in_tree(&self.playlists, id)
    }

    pub fn playlists(&self) -> &[m::PlaylistNode] {
        &self.playlists
    }

    pub fn playlist_revision(&self, id: &str) -> u64 {
        self.playlist_revisions.get(id).copied().unwrap_or(0)
    }

    pub fn summaries(&self) -> Vec<pb::PresentationSummary> {
        self.presentations.values().map(|e| convert::summary(&e.doc, e.revision)).collect()
    }

    pub fn playlist_tree(&self) -> Vec<pb::PlaylistNode> {
        self.playlists.iter().map(|n| convert::playlist(n, &|id| self.playlist_revision(id))).collect()
    }

    /// Applies one client edit, all ops or none. Returns the event to broadcast and the new revision.
    pub fn apply_presentation(&mut self, e: &pb::EditPresentation) -> Result<(pb::event::Kind, u64), pb::Error> {
        self.apply_presentation_with(e, None)
    }

    /// [`Library::apply_presentation`] through the spelling net: text that enters (typed, pasted,
    /// replaced) gets the automatic corrections, recorded in the document and listed in the event; undo
    /// and accept ops change the record. A verified song refuses a pronoun change until confirmed.
    pub fn apply_presentation_with(&mut self, e: &pb::EditPresentation, spelling: Option<&Spelling>) -> Result<(pb::event::Kind, u64), pb::Error> {
        self.apply_presentation_if(e, spelling, |_| true)
    }

    /// Evaluate the complete edit on the show thread before assigning its revision or publishing it.
    pub fn apply_presentation_if(
        &mut self, e: &pb::EditPresentation, spelling: Option<&Spelling>,
        preserves_live: impl FnOnce(&m::Presentation) -> bool,
    ) -> Result<(pb::event::Kind, u64), pb::Error> {
        use pb::presentation_op::Op;
        if e.save_lyrics_for_next_take && !e.protect_live_lyrics {
            return Err(error(ErrorCode::BadRequest, "Saving for the next take requires live lyric protection."));
        }
        let current = self.presentations.get(e.id.as_str());
        let current_revision = current.map_or(0, |c| c.revision);
        if e.base_revision != current_revision {
            let what = if current.is_some() { "changed since" } else { "does not exist at" };
            let mut err = error(ErrorCode::StaleRevision, format!("presentation {} {what} revision {}", e.id, e.base_revision));
            err.current_revision = current_revision;
            return Err(err);
        }
        let revision = current_revision.max(self.removed_presentations.get(e.id.as_str()).copied().unwrap_or(0)) + 1;
        if matches!(e.ops.as_slice(), [pb::PresentationOp { op: Some(Op::Delete(_)) }]) {
            if e.protect_live_lyrics {
                return Err(error(ErrorCode::Rejected, "LIVE_LYRICS_CHANGED"));
            }
            if self.references_presentation(&e.id) {
                return Err(error(ErrorCode::Rejected, "PRESENTATION_IN_USE"));
            }
            if self.presentations.remove(e.id.as_str()).is_none() {
                return Err(error(ErrorCode::NotFound, format!("no presentation {}", e.id)));
            }
            self.removed_presentations.insert(Arc::from(e.id.as_str()), revision);
            return Ok((pb::event::Kind::PresentationRemoved(pb::PresentationRemoved { id: e.id.clone(), revision }), revision));
        }
        let old = current.map(|c| c.doc.clone());
        let mut doc = match &old {
            Some(d) => (**d).clone(),
            None if matches!(e.ops.first(), Some(pb::PresentationOp { op: Some(Op::Replace(_)) })) => m::Presentation::default(),
            None => return Err(error(ErrorCode::NotFound, format!("no presentation {}; create one with a replace op", e.id))),
        };
        let rejected = |m: String| error(ErrorCode::Rejected, m);
        let mut typed: Vec<(String, u32)> = Vec::new(); // boxes whose text was set: corrected below
        let mut changed: Vec<(String, u32)> = Vec::new(); // boxes changed by undo or accept
        let mut replaced = false;
        let mut made: Vec<m::Correction> = Vec::new();
        for op in &e.ops {
            match op.op.as_ref().ok_or_else(|| error(ErrorCode::BadRequest, "empty op"))? {
                Op::SetSlideText(t) => {
                    apply_op(&mut doc, &Op::SetSlideText(t.clone()))?;
                    typed.push((t.slide_id.clone(), t.element));
                }
                Op::SetSlideElements(x) => {
                    let texts = |d: &m::Presentation| -> Vec<Option<String>> {
                        d.groups.iter().flat_map(|g| &g.slides).find(|s| s.id == x.slide_id).map_or(Vec::new(), |s| {
                            s.elements.iter().map(|e| if let m::Element::Text(t) = e { Some(t.text.clone()) } else { None }).collect()
                        })
                    };
                    let before = texts(&doc);
                    apply_op(&mut doc, &Op::SetSlideElements(x.clone()))?;
                    // text boxes whose text is new (typed in the canvas, added) pass the spelling net
                    for (i, t) in texts(&doc).into_iter().enumerate() {
                        if t.is_some() && before.get(i).cloned().flatten() != t {
                            typed.push((x.slide_id.clone(), i as u32));
                        }
                    }
                }
                Op::Replace(p) => {
                    let (log, reference) = (std::mem::take(&mut doc.spelling), doc.reference.take());
                    apply_op(&mut doc, &Op::Replace(p.clone()))?;
                    // the record, the operator's decisions and the reference verdict stay with the document
                    (doc.spelling, doc.reference) = (log, reference);
                    // A new document cannot opt into legacy verification, and a
                    // replace cannot bypass safeguards on an imported document.
                    doc.verified = old.as_ref().is_some_and(|e| e.verified);
                    // Only an answered check clears the mark, never an editor with an older copy.
                    if let Some(e) = &old { doc.lyrics_unchecked = e.lyrics_unchecked; }
                    replaced = true;
                }
                Op::SetReference(r) => {
                    // the API carries no places yet: the stage's places stay until the stage replaces them
                    let places = doc.reference.take().map(|r| r.places).unwrap_or_default();
                    doc.reference = (!r.source.is_empty()).then(|| m::LyricReference {
                        source: r.source.clone(),
                        keep: r.keep.clone(),
                        prefer: r.prefer.iter().map(|w| (w.from.clone(), w.to.clone())).collect(),
                        places,
                    })
                }
                Op::UndoCorrections(u) => changed.extend(spelling::undo(&mut doc, &u.ids).map_err(rejected)?),
                Op::ApplySuggestion(c) => {
                    let done = spelling::accept(&mut doc, &convert::correction_back(c)).map_err(rejected)?;
                    changed.push((done.slide_id.clone(), done.element));
                    made.push(done);
                }
                Op::RejectSuggestion(c) => spelling::reject(&mut doc, &convert::correction_back(c)),
                other => apply_op(&mut doc, other)?,
            }
        }
        doc.id = e.id.clone(); // a replace cannot move a document to another id
        catalog(&mut doc);
        validate_parallel_text(&doc)?;
        if let Some(old) = old.as_deref().filter(|o| o.verified && !e.confirm_meaning_change) {
            let boxes: Vec<(String, u32)> = if replaced { text_boxes(old) } else { typed.iter().chain(&changed).cloned().collect() };
            let swaps = meaning_changes(old, &doc, &boxes);
            if !swaps.is_empty() {
                let mut err = error(ErrorCode::ConfirmMeaningChange, format!("{} changes a pronoun or a capital for God in a verified song", e.id));
                err.current_revision = current_revision;
                err.meaning_changes = swaps;
                return Err(err);
            }
        }
        if let Some(sp) = spelling.filter(|_| !matches!(doc.library.as_str(), "Song" | "SING" | "Teks rundown" | "Liturgi")) {
            if replaced {
                made.extend(spelling::correct_presentation(sp.net, &mut doc, sp.bibles));
            } else {
                for (slide, element) in &typed {
                    made.extend(spelling::correct_box(sp.net, &mut doc, slide, *element, true, sp.bibles));
                }
            }
        }
        if e.protect_live_lyrics && !preserves_live(&doc) {
            return Err(error(ErrorCode::Rejected, "LIVE_LYRICS_CHANGED"));
        }
        // The event carries what was applied: text ops with the corrected text, undo and accept as the
        // texts they produced, so clients need no spelling rules to follow.
        let text_op = |slide: &str, element: u32| pb::PresentationOp {
            op: Some(Op::SetSlideText(pb::SlideText { slide_id: slide.into(), element, text: box_text(&doc, slide, element).unwrap_or_default().into() })),
        };
        let mut ops = Vec::new();
        for op in &e.ops {
            match &op.op {
                Some(Op::SetSlideText(t)) => ops.push(text_op(&t.slide_id, t.element)),
                // the elements as stored, their text corrected
                Some(Op::SetSlideElements(x)) => ops.push(pb::PresentationOp {
                    op: Some(Op::SetSlideElements(pb::SlideElements {
                        slide_id: x.slide_id.clone(),
                        elements: doc.groups.iter().flat_map(|g| &g.slides).find(|s| s.id == x.slide_id).map_or(Vec::new(), |s| {
                            s.elements.iter().map(|e| pb::Element { kind: Some(convert::element(e)) }).collect()
                        }),
                    })),
                }),
                Some(Op::Replace(_)) => ops.push(pb::PresentationOp { op: Some(Op::Replace(convert::presentation(&doc))) }),
                Some(Op::UndoCorrections(_) | Op::ApplySuggestion(_)) => {}
                Some(Op::RejectSuggestion(_)) => {} // the text stays; only the record changes
                _ => ops.push(op.clone()),
            }
        }
        for (slide, element) in &changed {
            ops.push(text_op(slide, *element));
        }
        let summary = convert::summary(&doc, revision);
        let corrections = made.iter().map(convert::correction).collect();
        if current_revision == 0 {
            self.removed_presentations.remove(e.id.as_str());
        }
        self.presentations.insert(Arc::from(e.id.as_str()), Entry { revision, doc: Arc::new(doc) });
        Ok((pb::event::Kind::PresentationChanged(pb::PresentationChanged { id: e.id.clone(), revision, ops, summary: Some(summary), corrections }), revision))
    }

    /// A document the prep job prepared (crate::Prepared): stored as it is when nothing changed since
    /// its base revision; the event lists its corrections, so clients offer Undo as for an edit.
    pub fn apply_prepared(&mut self, p: &crate::Prepared) -> Result<(pb::event::Kind, u64), pb::Error> {
        let current_revision = self.presentations.get(p.id.as_str()).map_or(0, |c| c.revision);
        if current_revision == 0 || p.base_revision != current_revision {
            let mut err = error(ErrorCode::StaleRevision, format!("presentation {} changed since revision {}", p.id, p.base_revision));
            err.current_revision = current_revision;
            return Err(err);
        }
        let revision = current_revision + 1;
        let mut doc = (*p.doc).clone();
        doc.id = p.id.clone();
        validate_parallel_text(&doc)?;
        let ops = vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::Replace(convert::presentation(&doc))) }];
        let summary = convert::summary(&doc, revision);
        let corrections = p.corrections.iter().map(convert::correction).collect();
        self.presentations.insert(Arc::from(p.id.as_str()), Entry { revision, doc: Arc::new(doc) });
        Ok((pb::event::Kind::PresentationChanged(pb::PresentationChanged { id: p.id.clone(), revision, ops, summary: Some(summary), corrections }), revision))
    }

    /// A new presentation, with an id that the library does not have.
    pub fn add(&mut self, doc: m::Presentation) -> pb::event::Kind {
        let doc = Arc::new(doc);
        let revision = 1;
        self.presentations.insert(Arc::from(doc.id.as_str()), Entry { revision, doc: doc.clone() });
        let ops = vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::Replace(convert::presentation(&doc))) }];
        pb::event::Kind::PresentationChanged(pb::PresentationChanged {
            id: doc.id.clone(), revision, ops, summary: Some(convert::summary(&doc, revision)), ..Default::default()
        })
    }

    /// Renames a look and every slide action that switches to it, in one step: each presentation it
    /// touched gets a new revision, listed in the event. Undo is the same rename back.
    /// Renames a stage layout and every slide action that switches to it, as rename_look does.
    pub fn rename_stage_layout(&mut self, r: &pb::RenameStageLayout) -> Result<(pb::event::Kind, u64), pb::Error> {
        let to = r.to.trim();
        if to.is_empty() {
            return Err(error(ErrorCode::BadRequest, "a stage layout needs a name"));
        }
        if self.stage_layouts.iter().any(|l| l == to) {
            return Err(error(ErrorCode::Rejected, format!("there is already a stage layout {to}")));
        }
        let i = self.stage_layouts.iter().position(|l| *l == r.from).ok_or_else(|| error(ErrorCode::NotFound, format!("no stage layout {}", r.from)))?;
        Arc::make_mut(&mut self.stage_layouts)[i] = to.to_owned();
        let uses = |p: &m::Presentation| p.groups.iter().flat_map(|g| &g.slides).flat_map(|s| &s.actions).any(|a| matches!(a, m::Action::StageLayout { name, .. } if *name == r.from));
        let mut changed = Vec::new();
        for (id, e) in self.presentations.clone().into_iter().filter(|(_, e)| uses(&e.doc)) {
            let mut doc = (*e.doc).clone();
            for a in doc.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).flat_map(|s| s.actions.iter_mut()) {
                if let m::Action::StageLayout { name, .. } = a
                    && *name == r.from
                {
                    *name = to.to_owned();
                }
            }
            let revision = e.revision + 1;
            changed.push(pb::PresentationRevision { id: id.to_string(), revision });
            self.presentations.insert(id, Entry { revision, doc: Arc::new(doc) });
        }
        Ok((pb::event::Kind::StageLayoutRenamed(pb::StageLayoutRenamed { from: r.from.clone(), to: to.to_owned(), presentations: changed }), 0))
    }

    pub fn rename_look(&mut self, r: &pb::RenameLook) -> Result<(pb::event::Kind, u64), pb::Error> {
        let to = r.to.trim();
        if to.is_empty() {
            return Err(error(ErrorCode::BadRequest, "a look needs a name"));
        }
        if self.looks.iter().any(|l| l == to) {
            return Err(error(ErrorCode::Rejected, format!("there is already a look {to}")));
        }
        let i = self.looks.iter().position(|l| *l == r.from).ok_or_else(|| error(ErrorCode::NotFound, format!("no look {}", r.from)))?;
        Arc::make_mut(&mut self.looks)[i] = to.to_owned();
        let mut changed = Vec::new();
        let uses = |p: &m::Presentation| p.groups.iter().flat_map(|g| &g.slides).flat_map(|s| &s.actions).any(|a| matches!(a, m::Action::AudienceLook { name } if *name == r.from));
        for (id, e) in self.presentations.clone().into_iter().filter(|(_, e)| uses(&e.doc)) {
            let mut doc = (*e.doc).clone();
            let mut hit = false;
            for a in doc.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).flat_map(|s| s.actions.iter_mut()) {
                if let m::Action::AudienceLook { name } = a
                    && *name == r.from
                {
                    *name = to.to_owned();
                    hit = true;
                }
            }
            if hit {
                let revision = e.revision + 1;
                changed.push(pb::PresentationRevision { id: id.to_string(), revision });
                self.presentations.insert(id, Entry { revision, doc: Arc::new(doc) });
            }
        }
        Ok((pb::event::Kind::LookRenamed(pb::LookRenamed { from: r.from.clone(), to: to.to_owned(), presentations: changed }), 0))
    }

    pub fn apply_playlist(&mut self, e: &pb::EditPlaylist) -> Result<(pb::event::Kind, u64), pb::Error> {
        use pb::playlist_op::Op;
        let Some(&current) = self.playlist_revisions.get(e.id.as_str()) else {
            return Err(error(ErrorCode::NotFound, format!("no playlist {}", e.id)));
        };
        if e.base_revision != current {
            let mut err = error(ErrorCode::StaleRevision, format!("playlist {} changed since revision {}", e.id, e.base_revision));
            err.current_revision = current;
            return Err(err);
        }
        let mut tree = (*self.playlists).clone();
        let node = node_mut(&mut tree, &e.id).expect("revisions and tree agree");
        for op in &e.ops {
            let items = &mut node.items;
            let bad = |what: String| error(ErrorCode::BadRequest, what);
            match op.op.as_ref().ok_or_else(|| bad("empty op".into()))? {
                Op::Rename(name) => node.name = name.clone(),
                Op::Insert(i) => {
                    let at = i.index as usize;
                    let item = i.item.as_ref().and_then(|x| x.kind.as_ref()).ok_or_else(|| bad("insert without an item".into()))?;
                    if at > items.len() {
                        return Err(bad(format!("insert at {at} past the end ({})", items.len())));
                    }
                    items.insert(at, convert::playlist_item_back(item)?);
                }
                Op::Remove(at) => {
                    if *at as usize >= items.len() {
                        return Err(bad(format!("no item {at}")));
                    }
                    items.remove(*at as usize);
                }
                Op::Set(i) => {
                    let at = i.index as usize;
                    let item = i.item.as_ref().and_then(|x| x.kind.as_ref()).ok_or_else(|| bad("set without an item".into()))?;
                    *items.get_mut(at).ok_or_else(|| bad(format!("no item {at}")))? = convert::playlist_item_back(item)?;
                }
                Op::Move(mv) => {
                    let (from, to) = (mv.from as usize, mv.to as usize);
                    if from >= items.len() || to >= items.len() {
                        return Err(bad(format!("move {from} -> {to} outside 0..{}", items.len())));
                    }
                    let item = items.remove(from);
                    items.insert(to, item);
                }
            }
        }
        let revision = current + 1;
        self.playlists = Arc::new(tree);
        self.playlist_revisions.insert(Arc::from(e.id.as_str()), revision);
        Ok((pb::event::Kind::PlaylistChanged(pb::PlaylistChanged { id: e.id.clone(), revision, ops: e.ops.clone() }), revision))
    }
}

/// The spelling net and the Bibles the core holds (scripture boxes are told apart by comparing them).
pub struct Spelling<'a> {
    pub net: &'a spelling::Net,
    pub bibles: &'a [&'a engine::bible::Bible],
}

fn box_text<'a>(doc: &'a m::Presentation, slide: &str, element: u32) -> Option<&'a str> {
    match doc.groups.iter().flat_map(|g| g.slides.iter()).find(|s| s.id == slide)?.elements.get(element as usize)? {
        m::Element::Text(t) => Some(&t.text),
        _ => None,
    }
}

fn text_boxes(doc: &m::Presentation) -> Vec<(String, u32)> {
    doc.groups
        .iter()
        .flat_map(|g| g.slides.iter())
        .flat_map(|s| s.elements.iter().enumerate().filter(|(_, e)| matches!(e, m::Element::Text(_))).map(|(i, _)| (s.id.clone(), i as u32)))
        .collect()
}

/// Pronoun suffixes and God-name capitals that differ between the old and new text of `boxes`.
fn meaning_changes(old: &m::Presentation, new: &m::Presentation, boxes: &[(String, u32)]) -> Vec<pb::MeaningChange> {
    let mut out = Vec::new();
    for (slide, element) in boxes {
        let (Some(a), Some(b)) = (box_text(old, slide, *element), box_text(new, slide, *element)) else { continue };
        for (before, after) in engine::spelling::pronoun_swaps(a, b) {
            out.push(pb::MeaningChange { slide_id: slide.clone(), element: *element, before, after });
        }
    }
    out
}

fn slide_mut<'a>(doc: &'a mut m::Presentation, id: &str) -> Result<&'a mut m::Slide, pb::Error> {
    doc.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).find(|s| s.id == id).ok_or_else(|| error(ErrorCode::NotFound, format!("no slide {id}")))
}

fn validate_parallel_text(doc: &m::Presentation) -> Result<(), pb::Error> {
    let rejected = |m: String| error(ErrorCode::Rejected, m);
    if !doc.liturgy_screen_id.is_empty() {
        doc.liturgy_pages().map_err(|msg| rejected(msg.into()))?;
    }
    let slides = || doc.groups.iter().flat_map(|g| &g.slides);
    let Some(first) = slides().find_map(|s| s.lyric_languages.as_deref()) else { return Ok(()); };
    if !matches!(doc.library.as_str(), "Song" | "SING") {
        return Err(rejected("Only songs can have lyric translations.".into()));
    }
    for slide in slides() {
        slide.validate_languages().map_err(|msg| rejected(msg.into()))?;
        let Some(pair) = slide.lyric_languages.as_deref() else {
            if slide.elements.iter().any(|e| matches!(e, m::Element::Text(t) if !t.text.trim().is_empty() && t.name != m::FIXED_TEMPLATE_TEXT)) {
                return Err(rejected("Each lyric slide needs its translations.".into()));
            }
            continue;
        };
        if pair.pairs_per_slide != first.pairs_per_slide {
            return Err(rejected("Use the same slide break setting throughout the song.".into()));
        }
        if pair.primary != first.primary || pair.source != first.source
            || !pair.translations.iter().map(|t| &t.language).eq(first.translations.iter().map(|t| &t.language)) {
            return Err(rejected("Use the same lyric languages on all slides.".into()));
        }
    }
    Ok(())
}

fn apply_op(doc: &mut m::Presentation, op: &pb::presentation_op::Op) -> Result<(), pb::Error> {
    use pb::presentation_op::Op;
    match op {
        Op::SetName(name) => doc.name = name.clone(),
        Op::SetSlideText(t) => {
            let slide = slide_mut(doc, &t.slide_id)?;
            match slide.elements.get_mut(t.element as usize) {
                Some(m::Element::Text(b)) => b.text = t.text.clone(),
                _ => return Err(error(ErrorCode::BadRequest, format!("element {} of slide {} is not a text box", t.element, t.slide_id))),
            }
        }
        Op::SetSlideElements(x) => slide_mut(doc, &x.slide_id)?.elements = x.elements.iter().filter_map(|e| e.kind.as_ref().map(convert::element_back)).collect(),
        Op::SetSlideNotes(n) => slide_mut(doc, &n.slide_id)?.notes = n.notes.clone(),
        Op::SetSlideLabel(l) => slide_mut(doc, &l.slide_id)?.label = l.label.clone(),
        Op::SetSlideEnabled(x) => slide_mut(doc, &x.slide_id)?.enabled = x.enabled,
        Op::RenameLyricSection(rename) => {
            let group = doc.groups.iter_mut().find(|g| g.id == rename.group_id && g.name == rename.before)
                .ok_or_else(|| error(ErrorCode::Rejected, "The lyric section changed. Review again."))?;
            if rename.after.trim().is_empty() || rename.after.chars().count() > 80 {
                return Err(error(ErrorCode::BadRequest, "Invalid lyric section name."));
            }
            group.name.clone_from(&rename.after);
        }
        Op::SelectArrangement(id) if id.is_empty() => doc.selected_arrangement = None,
        Op::SelectArrangement(id) => {
            if !doc.arrangements.iter().any(|a| &a.id == id) {
                return Err(error(ErrorCode::NotFound, format!("no arrangement {id}")));
            }
            doc.selected_arrangement = Some(id.clone());
        }
        Op::Replace(p) => *doc = convert::presentation_back(p),
        Op::LyricsChecked(_) => doc.lyrics_unchecked = false,
        Op::SetVerified(_) => return Err(error(ErrorCode::BadRequest, "Song verification is no longer editable.")),
        Op::UndoCorrections(_) | Op::ApplySuggestion(_) | Op::RejectSuggestion(_) | Op::SetReference(_) => return Err(error(ErrorCode::BadRequest, "spelling ops go through apply_presentation")),
        Op::Delete(_) => return Err(error(ErrorCode::BadRequest, "delete must be the only op")),
    }
    Ok(())
}
