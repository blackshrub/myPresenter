//! Prepare a private edit on the frame thread. Only the writer touches SQLite.
//! Live and preview commands keep running while an edit waits for its commit.
use super::{edited_look, edited_preset, edited_stage_layout, stage_now};
use api::{library::error, pb, pb::ErrorCode, Command};
use core::{cue::Cue, persist::{self, Save}, presets::card};
use engine::model::{Library, Look, StageLayout};
use std::{collections::HashSet, sync::mpsc::Sender};

/// A full restore also replaces rundowns and templates. A content import keeps them.
pub(super) fn changes_library(command: &Command, plans: bool) -> bool {
    use Command::*;
    match command {
        EditTemplate(_) | EditRundown(_) => plans,
        ImportProPresenter { .. } | RestoreBackup { .. } | EditPresentation(_)
        | EditPlanSong(_) | EditPlaylist(_) | RenameLook(_) | RenameStageLayout(_)
        | EditDisplayPreset(_) | EditLook(_) | EditStageLayout(_) | EditBackground(_) | DuplicateDisplayPreset(_)
        | ApplyLyricFit(_) | Prepared(_) | ImportDeck(..) | AddSongs { .. } => true,
        _ => false,
    }
}

/// A card whose own part is only a background or movement keeps following its preset. The clients send
/// the whole layout; what the preset already has stays out of the card.
fn follow_presets(command: &mut Command, cue: &Cue, lib: &Library) -> Result<(), pb::Error> {
    use pb::{edit_rundown, edit_template, item, playlist_item};
    let (segments, template) = match command {
        Command::EditRundown(e) => match &mut e.change {
            Some(edit_rundown::Change::Replace(r)) => (&mut r.segments, false),
            _ => return Ok(()),
        },
        Command::EditTemplate(e) => match &mut e.change {
            Some(edit_template::Change::Replace(t)) => (&mut t.segments, true),
            _ => return Ok(()),
        },
        _ => return Ok(()),
    };
    let mut sources = None;
    for item in segments.iter_mut().flat_map(|s| &mut s.items) {
        // In a rundown the cards of its template come back as they are.
        if !template && item.level == pb::ItemLevel::Template as i32 { continue; }
        let kind = match &item.kind {
            Some(item::Kind::Presentation(p)) if p.display_override.is_some() =>
                playlist_item::Kind::Presentation(p.clone()),
            Some(item::Kind::Media(m)) if m.display_override.is_some() =>
                playlist_item::Kind::Media(m.clone()),
            _ => continue,
        };
        let mut card = api::convert::playlist_item_back(&kind)?;
        let sources = sources.get_or_insert_with(|| {
            let now = stage_now(cue, lib);
            card::sources(&now.looks, &now.stage_layouts, &cue.show.auto)
        });
        card::follow_saved(&mut card, sources);
        item.kind = api::convert::playlist_item(&card).kind.map(|k| match k {
            playlist_item::Kind::Presentation(p) => item::Kind::Presentation(p),
            playlist_item::Kind::Media(m) => item::Kind::Media(m),
            _ => unreachable!("a card stays the kind it is"),
        });
    }
    Ok(())
}

pub(super) enum Change {
    Documents {
        command: Box<Command>,
        next: api::Library,
        events: Vec<pb::event::Kind>,
    },
    Duplicate(Box<Look>, Option<Box<StageLayout>>),
    Display(Box<Look>, Option<Box<StageLayout>>),
    Look(Box<Look>),
    Stage(Box<StageLayout>),
    Backgrounds(Vec<background::Made>),
}

pub(super) struct Pending {
    pub change: Change,
    pub reply: api::Reply,
    pub progress: HashSet<String>,
    wait: api::ReplyReceiver,
}

impl Pending {
    pub fn poll(slot: &mut Option<Self>) -> Option<(Self, Result<api::Answer, pb::Error>)> {
        let answer = api::poll_reply(&mut slot.as_mut()?.wait)?;
        Some((slot.take()?, answer))
    }
}

impl Change {
    pub fn prepare(
        command: Command, api: Option<&api::Api>, docs: &api::Library, cue: &Cue, lib: &Library,
    ) -> Result<(Self, pb::Done), pb::Error> {
        let mut done = pb::Done::default();
        let change = match command {
            Command::DuplicateDisplayPreset(preset) => {
                let name = preset.name.trim();
                let current = stage_now(cue, lib);
                if name.is_empty() || name.chars().count() > 64
                    || current.looks.iter().any(|l| l.name.eq_ignore_ascii_case(name))
                    || current.stage_layouts.iter().any(|s| s.name.eq_ignore_ascii_case(name))
                {
                    return Err(error(ErrorCode::BadRequest, "Choose a unique preset name of up to 64 characters."));
                }
                let mut look = current.looks.into_iter()
                    .find(|l| l.id == preset.source_id && !l.archived)
                    .ok_or_else(|| error(ErrorCode::NotFound, "The source preset is unavailable."))?;
                let mut stage = current.stage_layouts.into_iter().find(|s| s.name == look.name);
                if let Some(layout) = &mut stage {
                    layout.id = api::new_id();
                    layout.name = name.to_owned();
                }
                look.id = api::new_id();
                look.name = name.to_owned();
                done.id = look.id.clone();
                Self::Duplicate(Box::new(look), stage.map(Box::new))
            }
            Command::EditDisplayPreset(edit) => {
                let (look, stage) = edited_preset(cue, &lib.screens, *edit)?;
                Self::Display(Box::new(look), stage.map(Box::new))
            }
            Command::EditLook(edit) => Self::Look(Box::new(
                edited_look(cue, &lib.screens, edit.look, false).map_err(|e| error(ErrorCode::BadRequest, e))?,
            )),
            Command::EditStageLayout(edit) => Self::Stage(Box::new(
                edited_stage_layout(cue, edit.layout).map_err(|e| error(ErrorCode::BadRequest, e))?,
            )),
            Command::EditBackground(e) if e.delete && cue.show.shows_background(&format!("{}{}", background::PATH, e.id)) =>
                return Err(error(ErrorCode::Rejected, "DELETE_ON_AIR")),
            Command::EditBackground(edit) => {
                let (list, id) = core::backgrounds::edited(&lib.backgrounds, edit)?;
                done.id = id;
                Self::Backgrounds(list)
            }
            Command::EditPresentation(e) if !cue.show.cleared && cue.show.presentation.id == e.id
                && e.ops.iter().any(|op| matches!(op.op, Some(pb::presentation_op::Op::Delete(_)))) =>
                return Err(error(ErrorCode::Rejected, "DELETE_ON_AIR")),
            Command::EditRundown(e) if matches!(e.change, Some(pb::edit_rundown::Change::Delete(_)))
                && cue.live_rundown() == Some(e.id.as_str()) =>
                return Err(error(ErrorCode::Rejected, "DELETE_ON_AIR")),
            Command::EditTemplate(e) if matches!(e.change, Some(pb::edit_template::Change::Delete(_)))
                && cue.live_rundown().and_then(|id| docs.rundown(id))
                    .is_some_and(|r| r.doc.template_id.as_deref() == Some(e.id.as_str())) =>
                return Err(error(ErrorCode::Rejected, "DELETE_ON_AIR")),
            Command::EditRundown(e) if !cue.accepts_countdown_target(&e) =>
                return Err(error(ErrorCode::Rejected, "The live segment changed. Check the segment before you save.")),
            Command::EditRundown(e) if cue.changes_live_range(&e) =>
                return Err(error(ErrorCode::Rejected, "Select another card in Live before changing this card’s slide order.")),
            mut command => {
                follow_presets(&mut command, cue, lib)?;
                let mut next = docs.clone();
                let for_next_take = matches!(&command, Command::EditPresentation(e) if e.save_lyrics_for_next_take);
                let (events, result) = api.and_then(|api| api.stage_edit_if(
                    &mut next, &command, |song| cue.show.accepts_lyric_save(song, for_next_take),
                )).ok_or_else(|| error(ErrorCode::BadRequest, "not an edit"))??;
                // An off-air edit (including one from myPlan) must not alter
                // a song another operator takes during the write.
                if let Command::EditPresentation(edit) = &mut command
                    && (cue.show.cleared || cue.show.presentation.id != edit.id)
                {
                    edit.protect_live_lyrics = true;
                }
                done = result;
                Self::Documents { command: Box::new(command), next, events }
            }
        };
        Ok((change, done))
    }

    fn write(&self, id: &str) -> Option<Save> {
        Some(match self {
            Self::Documents { command, next, .. } => return persist::save_for(command, next, id),
            Self::Duplicate(look, stage) => Save::AddDisplayPreset(look.clone(), stage.clone()),
            Self::Display(look, stage) => Save::DisplayPreset(look.clone(), stage.clone()),
            Self::Look(look) => Save::Look((**look).clone()),
            Self::Stage(stage) => Save::StageLayout((**stage).clone()),
            Self::Backgrounds(list) => Save::Backgrounds(list.clone()),
        })
    }

    pub fn submit(self, store: Option<&Sender<Save>>, done: pb::Done, reply: api::Reply) -> Pending {
        let (result, wait) = api::reply_channel();
        if let Some(tx) = store {
            if let Some(save) = self.write(&done.id) {
                persist::confirm(tx, save, done, result);
            } else {
                let _ = result.send(Err(error(ErrorCode::Rejected, "The edited object is missing.")));
            }
        } else {
            let _ = result.send(Ok(api::Answer::Done(done)));
        }
        Pending { change: self, reply, wait, progress: HashSet::new() }
    }
}
