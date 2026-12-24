//! The API's live commands to the cue engine, and its events and telemetry back to the API.
//! pb::LiveCommand, pb::LiveEvent and pb::Telemetry mirror core::cue case for case.

use crate::cue::{Command, Event, Telemetry};
use crate::show::{Kind as ContentKind, Layer, StageTimerOp, TimerOp};
use api::pb::{self, live_command::Cmd, live_event::Kind};

pub fn live(c: pb::LiveCommand) -> Result<Command, String> {
    let action = command(c.cmd.ok_or("empty live command")?)?;
    match c.expected {
        None => Ok(action),
        Some(expected) if matches!(action, Command::GoSlideIn { .. } | Command::GoItemId { .. } | Command::StartOver | Command::Next | Command::Previous | Command::DeckStep(_)) =>
            Ok(Command::AtRundown { expected, action: Box::new(action) }),
        Some(_) => Err("Expected a rundown command.".into()),
    }
}

pub fn command(c: Cmd) -> Result<Command, String> {
    Ok(match c {
        Cmd::GoSlide(g) if !g.item_id.is_empty() => Command::GoSlideIn {
            presentation_id: g.presentation_id,
            index: g.index as usize,
            item_id: g.item_id,
        },
        Cmd::GoSlide(g) => Command::GoSlide {
            presentation_id: g.presentation_id,
            index: g.index as usize,
            item: g.item.map(|i| i as usize),
        },
        Cmd::SelectRundown(id) => Command::SelectPlaylist { id },
        Cmd::GoItemId(id) => Command::GoItemId { id },
        Cmd::StartOver(_) => Command::StartOver,
        Cmd::SetDisplayPreset(name) => Command::SetDisplayPreset { name },
        Cmd::AutoDisplayPreset(_) => Command::AutoDisplayPreset,
        Cmd::SetOutputVisible(output) => Command::SetOutputVisible { screen_id: output.screen_id, visible: output.visible },
        Cmd::Standby(on) => Command::Standby(on),
        Cmd::ShowBackground(_) => Command::ShowBackground,
        Cmd::SegmentControl(c) => Command::SegmentControl(c),
        Cmd::DeckStep(step) => Command::DeckStep(step),
        Cmd::GoSection(section) => Command::GoSection(section),
        Cmd::GoNumber(number) => Command::GoNumber(number as usize),
        Cmd::Next(_) => Command::Next,
        Cmd::Previous(_) => Command::Previous,
        Cmd::SelectPlaylist(id) => Command::SelectPlaylist { id },
        Cmd::GoItem(i) => Command::GoItem { index: i as usize },
        Cmd::NextItem(_) => Command::NextItem,
        Cmd::PreviousItem(_) => Command::PreviousItem,
        Cmd::Clear(l) => Command::Clear(layer(l)?),
        Cmd::SetLook(name) => Command::SetLook { name },
        Cmd::AutoLook(_) => Command::AutoLook,
        Cmd::AutoStageLayout(screen_id) => Command::AutoStageLayout { screen_id },
        Cmd::SetStageLayout(s) => Command::SetStageLayout {
            screen_id: s.screen_id,
            name: s.name,
        },
        Cmd::Timer(t) => Command::Timer {
            op: match pb::TimerOp::try_from(t.op) {
                Ok(pb::TimerOp::Start) => TimerOp::Start,
                Ok(pb::TimerOp::Stop) => TimerOp::Stop,
                Ok(pb::TimerOp::Restart) => TimerOp::Restart,
                Ok(pb::TimerOp::Reset) => TimerOp::Reset,
                Ok(pb::TimerOp::Set) => TimerOp::Set(t.seconds),
                _ => return Err(format!("unknown timer op {}", t.op)),
            },
            name: t.name,
        },
        Cmd::StageMessage(m) => Command::StageMessage { text: m.text },
        Cmd::StageTimer(timer) => {
            use pb::stage_timer_command::Action;
            let op = match timer.action.ok_or("Choose a Stage timer action.")? {
                Action::StartSeconds(seconds) => StageTimerOp::Start(seconds),
                Action::Pause(_) => StageTimerOp::Pause,
                Action::Resume(_) => StageTimerOp::Resume,
                Action::End(_) => StageTimerOp::End,
            };
            Command::StageTimer { op, run_id: timer.run_id }
        }
        Cmd::Prop(p) if p.graphic.is_some() && p.on => Command::Graphic(p.graphic.unwrap()),
        Cmd::Prop(p) if p.graphic.is_some() => Command::HideGraphic(p.graphic.unwrap()),
        Cmd::Prop(p) => Command::Prop {
            name: p.name,
            on: p.on,
        },
        Cmd::Undo(_) => Command::Undo,
        Cmd::PlayAudio(a) => Command::PlayAudio {
            playlist_id: a.playlist_id,
            index: a.index as usize,
        },
    })
}

fn layer(l: i32) -> Result<Layer, String> {
    Ok(match pb::Layer::try_from(l) {
        Ok(pb::Layer::All) => Layer::All,
        Ok(pb::Layer::Slide) => Layer::Slide,
        Ok(pb::Layer::Background) => Layer::Background,
        Ok(pb::Layer::Props) => Layer::Props,
        Ok(pb::Layer::Messages) => Layer::Messages,
        Ok(pb::Layer::Audio) => Layer::Audio,
        _ => return Err(format!("unknown layer {l}")),
    })
}

pub fn event(e: Event) -> Kind {
    match e {
        Event::SlideChanged {
            presentation_id,
            index,
        } => Kind::SlideChanged(pb::GoSlide {
            presentation_id,
            index: index as u32,
            ..Default::default()
        }),
        Event::PlaylistSelected { id } => Kind::PlaylistSelected(id),
        Event::RundownSelected { id } => Kind::RundownSelected(id),
        Event::ItemChanged { id } => Kind::ItemChanged(id),
        Event::StartedOver { run } => Kind::StartedOver(run),
        Event::PlaylistItemChanged { index } => Kind::PlaylistItemChanged(index as u32),
        Event::BackgroundChanged { path } => {
            Kind::BackgroundChanged(pb::BackgroundChanged { path })
        }
        Event::Cleared(l) => Kind::Cleared(match l {
            Layer::All => pb::Layer::All,
            Layer::Slide => pb::Layer::Slide,
            Layer::Background => pb::Layer::Background,
            Layer::Props => pb::Layer::Props,
            Layer::Messages => pb::Layer::Messages,
            Layer::Audio => pb::Layer::Audio,
        } as i32),
        Event::LookChanged { name } => Kind::LookChanged(name),
        Event::StageLayoutChanged { screen_id, name } => {
            Kind::StageLayoutChanged(pb::SetStageLayout { screen_id, name })
        }
        Event::TimerChanged { name } => Kind::TimerChanged(name),
        Event::StageMessageChanged { text } => Kind::StageMessageChanged(pb::StageMessage { text }),
        Event::PropChanged { name, on } => Kind::PropChanged(pb::Prop { name, on, graphic: None }),
        Event::AudioChanged { path } => Kind::AudioChanged(pb::AudioChanged { path }),
    }
}

/// `frame` and `time` are the master clock's; `wall_clock_ms` the PC's wall clock at that frame;
/// `outputs` the NDI screens' receivers and tally; `audio` what sounds and how loud.
pub fn telemetry(
    t: Telemetry,
    frame: u64,
    time: f64,
    wall_clock_ms: i64,
    outputs: &[pb::OutputState],
    audio: pb::AudioState,
) -> pb::Telemetry {
    pb::Telemetry {
        frame,
        time,
        wall_clock_ms,
        presentation_id: t.presentation_id,
        slide: t.slide.map(|s| s as u32),
        cue_preview: t.cue_preview,
        deck_navigation: t.deck_navigation,
        canva_sync: None,
        deck_boundary: t.deck_boundary,
        deck_copy_id: t.deck_copy_id,
        revised_slide: t.revised_slide.map(|s| s as u32),
        on_air_revision: t.on_air_revision,
        stage_after_clear: t.stage_after_clear,
        slides: t.slides as u32,
        transition_progress: t.transition_progress,
        look: t.look,
        look_auto: t.look_auto,
        look_picked: t.look_picked,
        // the look on air's options: the frame loop fills them in (it holds the Look)
        text_backdrop: 0,
        entrance: 0,
        kind: t.kind.map_or(pb::ContentKind::Unspecified, |k| match k {
            ContentKind::FullPicture => pb::ContentKind::FullPicture,
            ContentKind::Lyrics => pb::ContentKind::Lyrics,
            ContentKind::Scripture => pb::ContentKind::Scripture,
            ContentKind::Presentation => pb::ContentKind::Presentation,
        }) as i32,
        advance_at: t.advance_at,
        advance_after_video: t.advance_after_video,
        video_start: t.video.map(|v| v.0),
        video_end: t.video.map(|v| v.1),
        // The title clock and readiness timestamps must agree with Stage
        // before the operator puts the first rundown card on air, too.
        booth_second: Some({
            let (h, m, s) = crate::wall::now();
            h * 3600 + m * 60 + s
        }),
        segment: t.segment,
        playing_media: None,
        media_failed: false,
        timers: t
            .timers
            .into_iter()
            .map(|(name, remaining, running)| pb::TimerState {
                name,
                remaining,
                running,
            })
            .collect(),
        stage_timer: t.stage_timer.map(|(remaining, running, run_id)| pb::StageTimerState { remaining, running, run_id }),
        stage_message: t.stage_message,
        props: t.props,
        graphic: t.graphic,
        background: t.background,
        stage_layouts: t
            .stage_layouts
            .into_iter()
            .map(|(screen_id, layout, auto, picked)| pb::StageLayoutState {
                screen_id,
                layout,
                auto,
                picked,
            })
            .collect(),
        playlist: t.playlist,
        playlist_item: t.playlist_item.map(|i| i as u32),
        rundown: t.rundown,
        progress: t.progress.map(|p| pb::RundownProgress {
            resume: p.resume.as_ref().map(api::convert::resume),
            item_id: p.item.unwrap_or_default(),
            done: p.done,
            skipped: p.skipped,
            run: p.run,
        }),
        arrangement: t.arrangement,
        group_order: t.group_order,
        slide_range: t.slide_range.as_ref().map(api::convert::slide_range_pb),
        audio: t.audio,
        outputs: outputs.to_vec(),
        audio_state: Some(audio),
        laptop: Some(crate::laptop::input().status()),
        ..Default::default() // update_ready: the frame loop's
    }
}
