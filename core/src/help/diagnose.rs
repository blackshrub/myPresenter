//! Emergency: deterministic checks on what the core knows, run in microseconds on the core thread
//! before any model is asked. Each cause names what is wrong; most carry a one-click fix that the
//! operator approves (the UI sends the fix's ordinary request).

use api::pb::{self, HelpActionKind as K, HelpCauseKind as C, HelpSymptom as S};

/// The live state the checks read, copied on the core thread.
#[derive(Clone, Debug, Default)]
pub struct Facts {
    /// The presentation loaded in the show, when there is one.
    pub on_air: Option<OnAir>,
    pub look: Option<String>,
    pub looks: Vec<LookFacts>,
    /// The look Auto would show now, as the cue engine resolves it without the operator's pick: the
    /// slides' own looks, else the one for what they show (None with Auto off and no own look).
    pub expected_look: Option<String>,
    /// The operator picked the look on air (it holds until another item goes live, or Auto).
    pub look_picked: bool,
    pub screens: Vec<ScreenFacts>,
    /// Stage layouts: name and how many elements it draws.
    pub layouts: Vec<(String, usize)>,
    /// The audio track on air.
    pub audio: Option<String>,
    /// A video with sound plays.
    pub video_sound: bool,
    /// The configured output device: "" none, "default", or a name.
    pub device: String,
    pub device_open: bool,
    pub gain_db: f32,
    /// What Undo would put back: the audio track and the look of the newest step.
    pub undo_audio: Option<String>,
    pub undo_look: Option<String>,
}

#[derive(Clone, Debug, Default)]
pub struct OnAir {
    pub presentation_id: String,
    pub name: String,
    pub library: String,
    /// Playing-order index of the current slide (on air, or the one cleared).
    pub index: usize,
    /// A previous enabled slide in this card. Emergency must not step into another card.
    pub previous: Option<usize>,
    pub slides: usize,
    pub item: Option<u32>,
    pub cleared: bool,
    /// The current slide's first text line.
    pub first_line: String,
}

#[derive(Clone, Debug, Default)]
pub struct LookFacts {
    pub name: String,
    /// Screens (ids) on which this look does not show slides.
    pub hides: Vec<String>,
}

#[derive(Clone, Debug, Default)]
pub struct ScreenFacts {
    pub id: String,
    pub name: String,
    pub stage: bool,
    pub ndi: bool,
    /// Off: the screen is not drawn anywhere ("none").
    pub out: bool,
    /// NDI receivers, when the core reports them.
    pub receivers: Option<u32>,
    /// The stage layout this screen shows now, and the one it starts with.
    pub layout: Option<String>,
    pub start_layout: Option<String>,
    /// The layout Auto would show now (the slides' own, else the one for what they show), and
    /// whether the operator picked the one on air.
    pub auto_layout: Option<String>,
    pub picked: bool,
}

/// Audio levels at or below this are "down" in an emergency.
const GAIN_LOW_DB: f32 = -30.0;

fn action(kind: K) -> pb::HelpAction {
    pb::HelpAction {
        kind: kind as i32,
        ..Default::default()
    }
}

fn fix(actions: Vec<pb::HelpAction>) -> Option<pb::HelpProposal> {
    Some(pb::HelpProposal {
        id: api::new_id(),
        actions,
    })
}

fn cause(
    kind: C,
    name: &str,
    detail: &str,
    number: i32,
    fix: Option<pb::HelpProposal>,
) -> pb::HelpCause {
    pb::HelpCause {
        kind: kind as i32,
        name: name.to_owned(),
        detail: detail.to_owned(),
        number,
        fix,
    }
}

fn live(cmd: pb::live_command::Cmd) -> Option<pb::LiveCommand> {
    Some(pb::LiveCommand { expected: None, cmd: Some(cmd) })
}

/// The causes that explain `symptom`, most likely first. Empty: nothing the core knows explains it.
pub fn diagnose(symptom: S, f: &Facts) -> Vec<pb::HelpCause> {
    let mut out = Vec::new();
    let audience: Vec<&ScreenFacts> = f.screens.iter().filter(|s| !s.stage && s.out).collect();
    match symptom {
        S::Black | S::Lyrics => {
            match &f.on_air {
                None => out.push(cause(C::NothingOnAir, "", "", 0, None)),
                Some(a) if a.cleared => out.push(slide_cleared(a)),
                Some(_) => {}
            }
            // the look hides slides on screens where the look Auto would show (the slides' own, else
            // the one for what they show) shows them: the church's "Lirik" hides BG Only by design
            if let Some(look) = &f.look {
                let hides = |name: &str| {
                    f.looks
                        .iter()
                        .find(|l| l.name == name)
                        .map(|l| l.hides.clone())
                        .unwrap_or_default()
                };
                let now = hides(look);
                let expected = f.expected_look.clone().filter(|d| d != look);
                let base = expected.as_deref().map(hides);
                let hidden: Vec<&ScreenFacts> = audience
                    .iter()
                    .filter(|s| now.contains(&s.id))
                    .filter(|s| match &base {
                        Some(b) => !b.contains(&s.id),
                        None => now.len() >= audience.len(), // Auto shows this look: only one that hides every screen
                    })
                    .copied()
                    .collect();
                if !hidden.is_empty() {
                    let names: Vec<&str> = hidden.iter().map(|s| s.name.as_str()).collect();
                    let fix = match expected {
                        // the operator's pick hides them: Auto, as the Display tool's Auto does
                        Some(to) if f.look_picked => {
                            let mut a = action(K::AutoDisplayPreset);
                            a.name = to;
                            a.live = true;
                            a.live_command =
                                live(pb::live_command::Cmd::AutoDisplayPreset(pb::Empty {}));
                            Some(a)
                        }
                        to => to
                            .or_else(|| {
                                f.looks
                                    .iter()
                                    .find(|l| hidden.iter().all(|s| !l.hides.contains(&s.id)))
                                    .map(|l| l.name.clone())
                            })
                            .map(|to| {
                                let mut a = action(K::SetDisplayPreset);
                                a.name = to.clone();
                                a.live = true;
                                a.live_command = live(pb::live_command::Cmd::SetDisplayPreset(to));
                                a
                            }),
                    };
                    out.push(cause(
                        C::LookHides,
                        look,
                        &names.join(", "),
                        0,
                        fix.and_then(|a| self::fix(vec![a])),
                    ));
                }
            }
            for s in &audience {
                if s.ndi && s.receivers == Some(0) {
                    out.push(cause(C::NoReceiver, &s.name, "", 0, None));
                }
            }
        }
        S::Sound => {
            if f.device.is_empty() {
                out.push(cause(C::NoDevice, "", "", 0, None));
            } else if !f.device_open {
                out.push(cause(C::DeviceMissing, &f.device, "", 0, None));
            }
            if f.audio.is_none() && !f.video_sound {
                match &f.undo_audio {
                    Some(track) => {
                        let mut a = action(K::Undo);
                        a.name = file_name(track);
                        a.live = true;
                        a.live_command = live(pb::live_command::Cmd::Undo(pb::Empty {}));
                        out.push(cause(
                            C::AudioCleared,
                            &file_name(track),
                            "",
                            0,
                            fix(vec![a]),
                        ));
                    }
                    None => out.push(cause(C::NothingSounding, "", "", 0, None)),
                }
            }
            if f.gain_db <= GAIN_LOW_DB && !f.device.is_empty() {
                let mut a = action(K::SetSetting);
                a.name = "audio_gain_db".into();
                a.text = "0".into();
                a.target = f.gain_db.to_string();
                a.live = true;
                // the core fills `settings` with the stored settings and this one change
                out.push(cause(
                    C::GainLow,
                    "",
                    "",
                    f.gain_db.round() as i32,
                    fix(vec![a]),
                ));
            }
        }
        S::WrongSlide => {
            if let Some(a) = &f.on_air {
                let fix = a.previous.filter(|_| !a.cleared).map(|index| {
                    let mut p = action(K::Previous);
                    p.name = a.name.clone();
                    p.position = index as u32 + 1;
                    p.live = true;
                    p.live_command = live(pb::live_command::Cmd::Previous(pb::Empty {}));
                    p
                });
                let c = if a.cleared {
                    slide_cleared(a)
                } else {
                    cause(
                        C::OnAir,
                        &a.name,
                        &a.first_line,
                        a.index as i32 + 1,
                        fix.and_then(|p| self::fix(vec![p])),
                    )
                };
                out.push(c);
            } else {
                out.push(cause(C::NothingOnAir, "", "", 0, None));
            }
        }
        S::Stage => {
            let stages: Vec<&ScreenFacts> = f.screens.iter().filter(|s| s.stage && s.out).collect();
            if stages.is_empty() {
                out.push(cause(C::NoStage, "", "", 0, None));
            }
            for s in stages {
                let empty = |l: &str| f.layouts.iter().any(|(n, e)| n == l && *e == 0);
                match &s.layout {
                    Some(l) if empty(l) => {
                        let fix = stage_fix(f, s, Some(l));
                        out.push(cause(
                            C::StageEmpty,
                            l,
                            &s.name,
                            0,
                            fix.and_then(|a| self::fix(vec![a])),
                        ));
                    }
                    None => {
                        let fix = stage_fix(f, s, None);
                        out.push(cause(
                            C::LayoutCleared,
                            "",
                            &s.name,
                            0,
                            fix.and_then(|a| self::fix(vec![a])),
                        ));
                    }
                    _ => {}
                }
                if s.ndi && s.receivers == Some(0) {
                    out.push(cause(C::NoReceiver, &s.name, "", 0, None));
                }
            }
        }
        // The UI answers "the core is not answering" itself: a core that diagnoses is answering.
        S::Frozen | S::Unspecified => {}
    }
    out
}

/// A layout for stage screen `s` that draws something: the one Auto would show (Auto itself when the
/// operator's pick is the trouble), else the one it starts with, else the first that draws anything.
fn stage_fix(f: &Facts, s: &ScreenFacts, now: Option<&str>) -> Option<pb::HelpAction> {
    let draws =
        |l: &String| Some(l.as_str()) != now && f.layouts.iter().any(|(n, e)| n == l && *e > 0);
    let mut a = action(K::SetStageLayout);
    a.target = s.name.clone();
    a.live = true;
    if let Some(to) = s.auto_layout.clone().filter(draws) {
        a.name = to.clone();
        if s.picked {
            a.kind = K::AutoStageLayout as i32;
            a.live_command = live(pb::live_command::Cmd::AutoStageLayout(s.id.clone()));
            return Some(a);
        }
        a.live_command = live(pb::live_command::Cmd::SetStageLayout(pb::SetStageLayout {
            screen_id: s.id.clone(),
            name: to,
        }));
        return Some(a);
    }
    let to = s.start_layout.clone().filter(draws).or_else(|| {
        f.layouts
            .iter()
            .find(|(_, e)| *e > 0)
            .map(|(n, _)| n.clone())
    })?;
    a.name = to.clone();
    a.live_command = live(pb::live_command::Cmd::SetStageLayout(pb::SetStageLayout {
        screen_id: s.id.clone(),
        name: to,
    }));
    Some(a)
}

fn slide_cleared(a: &OnAir) -> pb::HelpCause {
    let mut s = action(K::ShowSlide);
    s.name = a.name.clone();
    s.position = a.index as u32 + 1;
    s.live = true;
    s.live_command = live(pb::live_command::Cmd::GoSlide(pb::GoSlide {
        presentation_id: a.presentation_id.clone(),
        index: a.index as u32,
        item: a.item,
        ..Default::default()
    }));
    cause(
        C::SlideCleared,
        &a.name,
        &a.first_line,
        a.index as i32 + 1,
        fix(vec![s]),
    )
}

fn file_name(path: &str) -> String {
    path.rsplit(['/', '\\']).next().unwrap_or(path).to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The church's setup: Broadcast, Screen, BG Only and a stage screen; Lirik hides slides on BG
    /// Only by design, Not Show Broadcast hides them on Broadcast.
    fn church() -> Facts {
        let screen = |id: &str, name: &str, stage: bool| ScreenFacts {
            id: id.into(),
            name: name.into(),
            stage,
            ndi: !stage,
            out: true,
            receivers: (!stage).then_some(1),
            layout: stage.then(|| "Lirik".into()),
            start_layout: stage.then(|| "Lirik".into()),
            auto_layout: stage.then(|| "Lirik".into()),
            picked: false,
        };
        Facts {
            on_air: Some(OnAir {
                presentation_id: "p".into(),
                name: "Besar Setia-Mu".into(),
                library: "Song".into(),
                index: 3,
                previous: Some(2),
                slides: 9,
                item: Some(2),
                cleared: false,
                first_line: "Besar setia-Mu".into(),
            }),
            look: Some("Lirik".into()),
            looks: vec![
                LookFacts {
                    name: "Lirik".into(),
                    hides: vec!["bg".into()],
                },
                LookFacts {
                    name: "Not Show Broadcast".into(),
                    hides: vec!["bc".into()],
                },
                LookFacts {
                    name: "Khotbah".into(),
                    hides: vec![],
                },
            ],
            expected_look: Some("Lirik".into()),
            screens: vec![
                screen("bc", "Broadcast", false),
                screen("sc", "Screen", false),
                screen("bg", "BG Only", false),
                screen("st", "Stage Screen", true),
            ],
            layouts: vec![("Lirik".into(), 2), ("Kosong".into(), 0)],
            device: "Radial".into(),
            device_open: true,
            audio: Some("walk-in.mp3".into()),
            ..Default::default()
        }
    }

    fn kinds(c: &[pb::HelpCause]) -> Vec<C> {
        c.iter().map(|c| C::try_from(c.kind).unwrap()).collect()
    }

    #[test]
    fn a_healthy_show_has_no_cause() {
        let f = church();
        for s in [S::Black, S::Lyrics, S::Sound, S::Stage] {
            assert!(diagnose(s, &f).is_empty(), "{s:?}");
        }
    }

    #[test]
    fn each_check_finds_its_cause_with_its_fix() {
        let mut f = church();
        f.on_air.as_mut().unwrap().cleared = true;
        let c = diagnose(S::Black, &f);
        assert_eq!(kinds(&c), [C::SlideCleared]);
        let a = &c[0].fix.as_ref().unwrap().actions[0];
        assert!(a.live && a.position == 4);
        assert!(
            matches!(a.live_command.as_ref().unwrap().cmd, Some(pb::live_command::Cmd::GoSlide(ref g)) if g.index == 3 && g.item == Some(2))
        );

        let mut f = church();
        f.look = Some("Not Show Broadcast".into());
        let c = diagnose(S::Lyrics, &f);
        assert_eq!(kinds(&c), [C::LookHides]);
        assert_eq!(c[0].detail, "Broadcast");
        assert_eq!(c[0].fix.as_ref().unwrap().actions[0].name, "Lirik");
        assert_eq!(
            c[0].fix.as_ref().unwrap().actions[0].kind,
            K::SetDisplayPreset as i32
        );
        // the operator picked it: the fix is Auto, which also ends the pick
        f.look_picked = true;
        let c = diagnose(S::Lyrics, &f);
        let a = &c[0].fix.as_ref().unwrap().actions[0];
        assert_eq!(
            (a.kind, a.name.as_str()),
            (K::AutoDisplayPreset as i32, "Lirik")
        );
        assert!(matches!(
            a.live_command.as_ref().unwrap().cmd,
            Some(pb::live_command::Cmd::AutoDisplayPreset(_))
        ));
        // the slides themselves ask for it: a choice, not a cause
        f.expected_look = Some("Not Show Broadcast".into());
        assert!(diagnose(S::Lyrics, &f).is_empty());

        let mut f = church();
        f.screens[1].receivers = Some(0);
        assert_eq!(kinds(&diagnose(S::Lyrics, &f)), [C::NoReceiver]);

        let mut f = church();
        f.audio = None;
        f.undo_audio = Some("C:\\Musik\\walk-in.mp3".into());
        let c = diagnose(S::Sound, &f);
        assert_eq!(kinds(&c), [C::AudioCleared]);
        assert_eq!(c[0].name, "walk-in.mp3");
        f.undo_audio = None;
        f.gain_db = -60.0;
        assert_eq!(
            kinds(&diagnose(S::Sound, &f)),
            [C::NothingSounding, C::GainLow]
        );
        f.device_open = false;
        assert_eq!(kinds(&diagnose(S::Sound, &f))[0], C::DeviceMissing);
        f.device = String::new();
        assert_eq!(kinds(&diagnose(S::Sound, &f))[0], C::NoDevice);

        let mut f = church();
        f.screens[3].layout = Some("Kosong".into());
        let c = diagnose(S::Stage, &f);
        assert_eq!(kinds(&c), [C::StageEmpty]);
        assert_eq!(c[0].fix.as_ref().unwrap().actions[0].name, "Lirik");
        f.screens[3].picked = true;
        let c = diagnose(S::Stage, &f);
        let a = &c[0].fix.as_ref().unwrap().actions[0];
        assert_eq!(
            (a.kind, a.name.as_str()),
            (K::AutoStageLayout as i32, "Lirik")
        );

        let c = diagnose(S::WrongSlide, &church());
        assert_eq!(kinds(&c), [C::OnAir]);
        assert_eq!(c[0].number, 4);
        assert_eq!(
            c[0].fix.as_ref().unwrap().actions[0].kind,
            K::Previous as i32
        );
    }
}
