//! Resolve once at the take. The order, not the number of times the operator
//! presses Next, determines the energy and the corrections for a repeat.
use super::*;
use engine::song_motion::{Cue, Page, plan};
use std::sync::OnceLock;

pub(super) struct Plans {
    song: Arc<Presentation>,
    order: Vec<(usize, usize)>,
    requested: Option<usize>,
    profiles: [OnceLock<Vec<Cue>>; 11],
}

pub fn song_plan(song: &Presentation, order: &[(usize, usize)], profile: u32) -> Vec<Cue> {
    song_plan_at(song, order, profile, None)
}

fn song_plan_at(
    song: &Presentation,
    order: &[(usize, usize)],
    profile: u32,
    requested: Option<usize>,
) -> Vec<Cue> {
    // Keep positions and repeats stable. As in the draft, a disabled page
    // contributes words only when the operator explicitly takes that page.
    let text: Vec<_> = order
        .iter()
        .enumerate()
        .map(|(i, &(g, s))| {
            let slide = &song.groups[g].slides[s];
            slide_text((slide.enabled || requested == Some(i)).then_some(slide))
        })
        .collect();
    let pages: Vec<_> = order
        .iter()
        .zip(&text)
        .map(|(&(g, _), text)| Page {
            section: &song.groups[g].name,
            text,
        })
        .collect();
    plan(&song.name, &pages, profile)
}

// The picture is the slide: it covers the screen or stands there without words. A logo beside the
// lyrics leaves the background of the song.
fn pictured(slide: &Slide) -> bool {
    has_picture(slide) && (slide_text(Some(slide)).trim().is_empty() || slide.elements.iter().any(|e| match e {
        ModelElement::Image { rect: [x, y, w, h], .. } | ModelElement::Video { rect: [x, y, w, h], .. } =>
            *x <= 0. && *y <= 0. && x + w >= slide.size[0] && y + h >= slide.size[1],
        _ => false,
    }))
}

// A slide of the song without words: an opening, an instrumental part or the end. Only its text is
// gone. Painted slides and clears bring their own picture.
fn wordless(slide: &Slide) -> bool {
    slide.background.is_none()
        && slide.source_text.is_none()
        && !slide.actions.iter().any(|a| {
            matches!(
                a,
                Action::Media {
                    foreground: true,
                    ..
                } | Action::Clear { .. }
                    | Action::ClearGroup { .. }
                    | Action::SlideDestination { stage_only: true }
            )
        })
        && slide.elements.iter().all(|e| match e {
            ModelElement::Text(t) => t.text.trim().is_empty(),
            ModelElement::Shape {
                style: None, color, ..
            } => color[..3] == [0.; 3],
            _ => false,
        })
}

/// The feed keyed over the camera, by its role.
pub(super) fn broadcast_feed(screen: &Screen) -> bool {
    screen.id.eq_ignore_ascii_case("broadcast") || screen.name.to_lowercase().contains("broadcast")
}

pub(super) struct Output {
    scene: Option<String>,
    pub previous: Option<String>,
    /// The ready background for these lyrics, when a file of the church cannot show.
    pub fallback: String,
    /// How much of a chorus and of a bridge shows, before this slide and at the end of the change.
    from: [f32; 2],
    parts: [f32; 2],
    pub lyric: Option<renderer::LyricMotion>,
}

impl Output {
    pub fn parts(&self, elapsed: f64) -> [f32; 2] {
        let x = (elapsed as f32 / 1.2).clamp(0., 1.);
        let x = x * x * (3. - 2. * x);
        [0, 1].map(|i| self.from[i] + (self.parts[i] - self.from[i]) * x)
    }
}

impl Show {
    // A draft has just the current and next slides. Resolve the current one
    // at its real position in the complete arrangement, on every output.
    pub(crate) fn preview_song(
        &mut self,
        pages: &[Page],
        index: usize,
        occurrence: u32,
        defaults: &Look,
        actions: Vec<Action>,
    ) {
        let mut p = self.presentation.clone();
        let doc = Arc::make_mut(&mut p);
        doc.library = "Song".into();
        let Some(slide) = doc.groups.first_mut().and_then(|g| g.slides.first_mut()) else {
            return;
        };
        // Consult the original cue only here. The draft Show must never
        // execute imported actions or advance to the next slide.
        slide.actions = actions;
        let slide = &p.groups[0].slides[0];
        self.animation = self.animation_for(&p, slide);
        self.direct_song(
            &p,
            slide,
            false,
            0.,
            Some((pages, index, occurrence, defaults)),
        );
    }

    pub(super) fn direct_song(
        &mut self,
        p: &Arc<Presentation>,
        slide: &Slide,
        sequential: bool,
        elapsed: f64,
        preview: Option<(&[Page], usize, u32, &Look)>,
    ) {
        let old = std::mem::take(&mut self.song_outputs);
        if !matches!(p.library.as_str(), "Song" | "SING")
            || pictured(slide)
            || self.lib.screens.is_empty()
        {
            self.song_plans = None;
            return;
        }
        let index = preview.map_or(self.index, |v| v.1);
        let quiet = kind(p, slide) != Some(Kind::Lyrics);
        if quiet && !wordless(slide) {
            return;
        }
        let requested = (!slide.enabled).then_some(index);
        if !self.song_plans.as_ref().is_some_and(|c| {
            Arc::ptr_eq(p, &c.song) && c.order == self.order && c.requested == requested
        }) {
            self.song_plans = Some(Arc::new(Plans {
                song: p.clone(),
                order: self.order.clone(),
                requested,
                profiles: Default::default(),
            }));
        }
        let plans = self.song_plans.as_ref().unwrap();
        let occurrence = preview.map_or_else(|| occurrence_at(&self.order, self.index), |v| v.2);
        let preset = if let Some((_, _, _, defaults)) = preview {
            Some(defaults)
        } else {
            self.auto
                .look(Kind::Lyrics)
                .and_then(|i| self.looks.get(i))
                .filter(|l| !self.look.as_ref().is_some_and(|v| Arc::ptr_eq(v, l)))
                .map(AsRef::as_ref)
        };
        let mut outputs = HashMap::new();
        for screen in &self.lib.screens {
            let id = screen.id.as_str();
            let broadcast_feed = broadcast_feed(screen);
            let broadcast = screen.alpha || broadcast_feed;
            if quiet && broadcast {
                continue;
            }
            // Same order as the picker: repeat, slide, card, preset for this
            // screen before any shared choice. A fixed effect wins a tie on
            // old saves. Phrases and backgrounds still inherit independently.
            let mut choices = Vec::new();
            let mut profile = 0;
            let mut fixed_first = false;
            let card = self.look.as_deref();
            for key in [id, ""].into_iter().take(if screen.stage { 1 } else { 2 }) {
                for (source, page, n, inherit) in [
                    (card, slide.id.as_str(), occurrence, false),
                    (card, slide.id.as_str(), 0, false),
                    (card, "", 0, false),
                    (preset, "", 0, true),
                ] {
                    let Some(look) = source else { continue };
                    let direction = look
                        .directions
                        .iter()
                        .find(|d| d.screen_id == key && d.slide_id == page && d.occurrence == n);
                    if profile == 0 {
                        if !fixed_first && (!inherit || look.lyric_default) {
                            fixed_first = if n > 0 {
                                direction.is_some_and(|d| d.motion.is_some())
                            } else if !page.is_empty() {
                                look.slide_motions
                                    .iter()
                                    .any(|m| m.screen_id == key && m.slide_id == page)
                            } else if key.is_empty() {
                                look.entrance != Entrance::None
                            } else {
                                look.screens.iter().any(|r| {
                                    r.screen_id == key
                                        && r.design.as_ref().is_some_and(|d| d.motion.is_some())
                                })
                            };
                        }
                        profile = direction.map_or(0, |d| d.profile);
                    }
                    choices.extend(direction);
                }
            }
            let row = self
                .animation
                .as_ref()
                .or_else(|| self.look.as_ref().filter(|_| quiet))
                .and_then(|l| l.screens.iter().find(|r| r.screen_id == id))
                .and_then(|r| r.design.as_ref()?.motion.as_ref());
            let specific = choices.iter().find_map(|d| {
                (!d.screen_id.is_empty() || row.is_none())
                    .then_some(d.motion.as_ref())
                    .flatten()
            });
            let by_mood = !screen.stage && !fixed_first && (1..=10).contains(&profile);
            let manual = if by_mood {
                Entrance::None
            } else {
                specific.or(row).map(|m| m.entrance).unwrap_or_else(|| {
                    self.animation
                        .as_ref()
                        .or(self.look.as_ref())
                        .map_or(Entrance::None, |l| l.entrance)
                })
            };
            if let Some(m) = specific.filter(|_| !quiet && !by_mood) {
                *motion_slot(Arc::make_mut(self.animation.get_or_insert_default()), id) =
                    Some(m.clone());
            }
            if screen.stage {
                continue;
            }
            // Text without motion says nothing about the background: that is a choice of its own.
            let mut moves = profile <= 10 && manual != Entrance::Off;
            let profile = if profile > 10 { 0 } else { profile };
            let cues = plans.profiles[profile as usize].get_or_init(|| {
                if let Some((pages, _, _, _)) = preview {
                    plan(&p.name, pages, profile)
                } else {
                    song_plan_at(p, &self.order, profile, requested)
                }
            });
            // Without words the background of the words before stays, and an opening has the first one.
            let sung = |cue: &&Cue| cue.energy > 0.;
            let Some(cue) = cues[..=index].iter().rev().find(sung).or_else(|| cues[index..].iter().find(sung)) else {
                continue;
            };
            let automatic = manual == Entrance::None;
            // A slide with a transition of its own keeps it.
            moves &= !automatic || quiet
                || matches!(self.transition.0, Transition::Cut | Transition::Dissolve | Transition::Fade);
            if automatic && moves && !quiet {
                // Some imported room outputs still send text over alpha.
                // An explicit mood can animate them without filling the key.
                let room_mood = screen.alpha
                    && !broadcast_feed
                    && (1..=10).contains(&profile)
                    && ["Screen", "LED"]
                        .iter()
                        .any(|name| screen.name.trim().eq_ignore_ascii_case(name));
                let m = if broadcast && !room_mood {
                    &cue.broadcast
                } else {
                    &cue.motion
                };
                *motion_slot(Arc::make_mut(self.animation.get_or_insert_default()), id) =
                    Some(m.clone());
            }
            let phrase = choices
                .iter()
                .find(|d| !d.phrase.is_empty())
                .map(|d| d.phrase.as_str());
            let accent = choices.iter().find_map(|d| d.accent).unwrap_or_else(|| {
                if phrase.is_some() {
                    1
                } else if broadcast || !automatic {
                    0
                } else {
                    cue.accent
                }
            });
            let continuity = if !sequential {
                0
            } else {
                choices
                    .iter()
                    .find_map(|d| d.continuity)
                    .unwrap_or(if broadcast || !automatic {
                        0
                    } else {
                        cue.continuity
                    })
            };
            let phrase = phrase.unwrap_or(&cue.phrase);
            let lyric =
                (moves && !quiet && (accent > 0 && !phrase.is_empty() || continuity > 0)).then(|| {
                    renderer::LyricMotion {
                        phrase: phrase.to_owned(),
                        accent: accent as u8,
                        continuity: continuity as u8,
                    }
                });
            // A background the church deleted since, or a camera it removed, leaves the song its automatic one.
            let fixed = choices.iter().find(|d| !d.scene.is_empty()).map(|d| d.scene.as_str())
                .filter(|scene| *scene == "off" || self.recipe(scene).is_some() || crate::cameras::name(scene).is_some());
            let clear = slide.actions.iter().any(|a|
                matches!(a, Action::Clear { target } if target == "background" || target == "all")
                || matches!(a, Action::ClearGroup { name } if name.eq_ignore_ascii_case("clear all")));
            let fallback = cue.background();
            let scene = match fixed {
                _ if screen.alpha || clear => None,
                Some("off") => None,
                Some(scene) => Some(scene.to_owned()),
                None if broadcast => None,
                None => Some(crate::song_scenes::prepared(&p.name, cue).map_or_else(|| fallback.clone(), |s| s.1)),
            };
            let living = |path: &String| path.starts_with(background::PATH) || crate::cameras::is_camera(path) || crate::videos::is_video(path);
            let before = old.get(id);
            let previous = before.and_then(|o| o.scene.as_ref())
                .filter(|prev| sequential && living(prev) && scene.as_ref().is_some_and(|s| s != *prev && living(s)))
                .cloned();
            let from = before.map_or(cue.parts(), |o| o.parts(elapsed));
            outputs.insert(
                id.to_owned(),
                Output {
                    scene,
                    previous,
                    fallback,
                    from,
                    parts: cue.parts(),
                    lyric,
                },
            );
        }
        self.song_outputs = Arc::new(outputs);
    }

    pub(super) fn song_scene(&self, screen: &Screen) -> Option<&str> {
        if self.item_background_hidden || screen.stage || screen.alpha {
            return None;
        }
        self.song_outputs.get(&screen.id)?.scene.as_deref()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn show() -> Show {
        let group = |name: &str, text: &str| model::Group {
            name: name.into(),
            id: name.into(),
            slides: vec![Slide {
                enabled: true,
                id: name.into(),
                elements: vec![ModelElement::Text(model::TextBox {
                    text: text.into(),
                    ..Default::default()
                })],
                ..Default::default()
            }],
            ..Default::default()
        };
        let p = Presentation {
            id: "a".into(),
            library: "Song".into(),
            name: "Bertepuk Tangan".into(),
            groups: vec![
                group("Verse", "Kita memuji"),
                group("Chorus", "Bertepuk tangan"),
            ],
            arrangements: vec![model::Arrangement {
                id: "a".into(),
                groups: ["Verse", "Chorus", "Verse", "Chorus"]
                    .map(String::from)
                    .into(),
                ..Default::default()
            }],
            selected_arrangement: Some("a".into()),
            ..Default::default()
        };
        let screens = ["led", "broadcast", "stage"]
            .map(|id| Screen {
                id: id.into(),
                stage: id == "stage",
                alpha: id == "broadcast",
                ..Default::default()
            })
            .into();
        Show::new(
            &Library {
                screens,
                ..Default::default()
            },
            Arc::new(p),
            1,
        )
    }

    fn entrance(s: &Show, id: &str) -> Entrance {
        let look = s.animation.as_ref().unwrap();
        let row = look.screens.iter().find(|r| r.screen_id == id).unwrap();
        row.design
            .as_ref()
            .unwrap()
            .motion
            .as_ref()
            .unwrap()
            .entrance
    }

    #[test]
    fn a_slide_mood_replaces_card_motion_only_on_that_output_in_live_and_preview() {
        let mut s = show();
        let mut card = model::CardDisplay::default();
        let fixed = |entrance| model::TextMotion {
            entrance,
            ..Default::default()
        };
        *motion_slot(&mut card.look, "led") = Some(fixed(Entrance::Off));
        *motion_slot(&mut card.look, "broadcast") = Some(fixed(Entrance::Rise));
        card.look.directions.push(model::SongDirection {
            screen_id: "led".into(),
            slide_id: "Verse".into(),
            profile: 2,
            ..Default::default()
        });
        s.set_item_preset(None, Some(&card));
        s.go(0, 1.);
        assert_eq!(entrance(&s, "led"), Entrance::Words);
        assert!(s.song_outputs.contains_key("led"));
        assert_eq!(entrance(&s, "broadcast"), Entrance::Rise);
        assert!(s.stage_entry(&s.lib.screens[2], 1.).is_none());
        s.go(1, 2.);
        assert_eq!(entrance(&s, "led"), Entrance::Off);
        assert!(s.song_outputs["led"].scene.is_some() && s.song_outputs["led"].lyric.is_none());
        s.preview_song(
            &[Page {
                section: "Verse",
                text: "Kita memuji",
            }],
            0,
            1,
            &Look::default(),
            vec![],
        );
        assert_eq!(entrance(&s, "led"), Entrance::Words);
        assert_eq!(entrance(&s, "broadcast"), Entrance::Rise);

        // A legacy slide can have both. Its own fixed choice still wins.
        card.look.slide_motions.push(model::SlideMotion {
            screen_id: "led".into(),
            slide_id: "Verse".into(),
            motion: fixed(Entrance::Lines),
        });
        s.set_item_preset(None, Some(&card));
        s.go(0, 3.);
        assert_eq!(entrance(&s, "led"), Entrance::Lines);

        // A stored override on a repeat stays local to that occurrence.
        card.look.directions.push(model::SongDirection {
            occurrence: 2,
            ..card.look.directions[0].clone()
        });
        s.set_item_preset(None, Some(&card));
        s.go(2, 4.);
        assert_eq!(
            entrance(&s, "led"),
            song_plan(&s.presentation, &s.order, 2)[2].motion.entrance
        );
        s.go(0, 5.);
        assert_eq!(entrance(&s, "led"), Entrance::Lines);
    }

    #[test]
    fn a_screen_mood_overrides_its_preset_but_a_shared_mood_cannot() {
        let base = show();
        let mut lib = (*base.lib).clone();
        let mut preset = Look {
            name: "Lirik".into(),
            id: "lyrics".into(),
            lyric_default: true,
            ..Default::default()
        };
        *motion_slot(&mut preset, "led") = Some(model::TextMotion {
            entrance: Entrance::Rise,
            ..Default::default()
        });
        lib.looks.push(preset);
        let mut s = Show::new(&lib, base.presentation.clone(), 1);
        let mut card = model::CardDisplay::default();
        card.look.directions.push(model::SongDirection {
            profile: 2,
            screen_id: "led".into(),
            ..Default::default()
        });
        s.set_item_preset(None, Some(&card));
        s.go(0, 1.);
        assert_eq!(entrance(&s, "led"), Entrance::Words);
        card.look.directions[0].screen_id.clear();
        s.set_item_preset(None, Some(&card));
        s.go(0, 2.);
        assert_eq!(entrance(&s, "led"), Entrance::Rise);
    }

    #[test]
    fn an_explicit_room_mood_keeps_the_alpha_key_and_the_broadcast_entrance() {
        let base = show();
        let mut lib = (*base.lib).clone();
        lib.screens[0].alpha = true;
        for name in ["Screen", " led "] {
            lib.screens[0].name = name.into();
            let mut s = Show::new(&lib, base.presentation.clone(), 1);
            assert_eq!(entrance(&s, "led"), entrance(&s, "broadcast"));
            let mut card = model::CardDisplay::default();
            card.look.directions.push(model::SongDirection {
                profile: 2,
                ..Default::default()
            });
            s.set_item_preset(None, Some(&card));
            s.go(0, 1.);
            assert_eq!(entrance(&s, "led"), Entrance::Words);
            assert_eq!(entrance(&s, "broadcast"), Entrance::Fade);
            assert!(s.stage_entry(&lib.screens[2], 1.).is_none());
            assert!(
                lib.screens
                    .iter()
                    .all(|screen| s.screen_background(screen).0.is_none())
            );
        }
    }

    #[test]
    fn a_song_shows_the_camera_it_names_and_its_own_background_when_the_camera_is_gone() {
        let _turn = crate::cameras::TURN.lock().unwrap_or_else(|e| e.into_inner());
        let shown = || {
            let mut show = show();
            let mut card = model::CardDisplay::default();
            card.look.directions.push(model::SongDirection { scene: "camera:front".into(), ..Default::default() });
            show.set_item_preset(None, Some(&card));
            show.go(0, 1.);
            show.song_outputs["led"].scene.clone()
        };
        crate::cameras::set(&[crate::cameras::Camera { id: "front".into(), name: "Pulpit".into(), source: "device:front".into() }]);
        assert_eq!(shown().as_deref(), Some("camera:front"));
        crate::cameras::set(&[]);
        assert!(shown().unwrap().starts_with(background::PATH));
    }

    #[test]
    fn a_take_after_clear_all_brings_back_the_background_of_the_card() {
        let song = show();
        let led = song.lib.screens[0].clone();
        let on = |s: &Show| s.screen_background(&led).0.map(str::to_owned);
        let switcher = Screen { key: Some(engine::model::KeyColor::Green), ..led.clone() };
        let mut card = song.clone();
        card.set_item_background(Some("card.mp4".into()));
        let mut media = song.clone();
        media.set_background(Some("media.mp4".into()));
        for (source, show) in [("song", song), ("card", card), ("media", media)] {
            let before = on(&show);
            assert!(before.is_some(), "{source}");
            assert_eq!(show.background_on_air(), before.as_deref(), "{source}: F3 has something to hide");
            assert!(show.screen_background(&switcher).0.is_none(), "{source}: the camera goes there");
            let mut s = show.clone();
            s.clear(Layer::All, 1.);
            s.clear(Layer::All, 2.);
            assert_eq!(on(&s), None, "{source}");
            let cleared = s.layers();
            s.go(0, 3.);
            assert_eq!(on(&s), before, "{source}");
            s.go(1, 4.);
            assert!(on(&s).is_some(), "{source}: the next slide");
            s.restore(&cleared, 5.);
            assert_eq!(on(&s), None, "{source}: undo of the take");
            s.go(0, 6.);
            assert_eq!(on(&s), before, "{source}: the take after undo");
            // F3 hides it until another card, before or after Clear all.
            for keys in [[Layer::Background, Layer::All], [Layer::All, Layer::Background]] {
                let mut s = show.clone();
                for layer in keys { s.clear(layer, 1.); }
                s.go(0, 2.);
                assert_eq!(on(&s), None, "{source}: hidden on purpose");
                assert_eq!(s.background_on_air(), None, "{source}");
            }
            // One command puts back the background alone, also some slides later.
            let mut s = show.clone();
            s.clear(Layer::Background, 1.);
            s.go(1, 2.);
            s.stage_message = Some("New".into());
            assert!(s.background_hidden() && on(&s).is_none(), "{source}");
            let hidden = s.layers();
            s.show_background();
            assert!(!s.background_hidden() && on(&s).is_some(), "{source}");
            assert_eq!((s.index, s.stage_message.as_deref()), (1, Some("New")), "{source}: nothing else changes");
            s.restore(&hidden, 3.);
            assert!(s.background_hidden() && on(&s).is_none(), "{source}: undo hides it again");
        }
    }

    #[test]
    fn imported_song_opens_on_the_first_sung_background_without_taking_the_words() {
        let base = show();
        let mut p = (*base.presentation).clone();
        p.name = "Ajaib Tuhan".into();
        p.groups[0].name = "Group".into();
        let intro = Slide {
            enabled: true,
            id: "opening".into(),
            size: [1920., 1080.],
            actions: vec![Action::AudienceLook {
                name: "Lirik".into(),
            }],
            elements: vec![ModelElement::Shape {
                name: String::new(),
                rect: [210., 67., 1499., 75.],
                color: [0., 0., 0., 1.],
                style: None,
            }],
            ..Default::default()
        };
        let mut disabled = p.groups[0].slides[0].clone();
        disabled.enabled = false;
        disabled.id = "hidden".into();
        p.groups[0].slides.splice(0..0, [intro, disabled]);
        let mut s = Show::new(&base.lib, Arc::new(p), 1);
        let screens = s.lib.screens.clone();
        let scene = s.screen_background(&screens[0]).0.unwrap().to_owned();
        assert_eq!(s.current().unwrap().id, "opening");
        assert!(slide_text(s.current()).is_empty());
        assert!(s.animation.is_none() && s.song_outputs["led"].lyric.is_none());
        assert!(s.screen_background(&screens[1]).0.is_none());
        assert!(s.screen_background(&screens[2]).0.is_none());
        assert_eq!(s.enabled_from(1, 1), Some(2));
        let plans = s.song_plans.clone().unwrap();
        let cues = plans.profiles[0].get().unwrap();
        assert_eq!(cues[1].energy, 0.);
        assert_eq!(s.song_outputs["led"].parts, cues[2].parts());
        s.go(2, 1.);
        assert_eq!(s.screen_background(&screens[0]).0, Some(scene.as_str()));
        assert!(!slide_text(s.current()).is_empty());
        s.go(4, 2.);
        assert_eq!(s.screen_background(&screens[0]).0, Some(scene.as_str()), "repeat");
        s.go(1, 3.);
        assert!(
            s.screen_background(&screens[0]).0.is_some(),
            "explicit take"
        );
        s.go(0, 4.);
        s.set_item_background(Some("custom.mp4".into()));
        assert_eq!(s.screen_background(&screens[0]).0, Some("custom.mp4"));
        s.clear(Layer::Background, 5.);
        assert!(s.screen_background(&screens[0]).0.is_none());
    }

    #[test]
    fn an_opening_respects_explicit_background_choices_and_requires_an_enabled_lyric() {
        let base = show();
        let mut p = (*base.presentation).clone();
        let opening = Slide {
            id: "opening".into(),
            enabled: true,
            label: "Intro".into(),
            ..Default::default()
        };
        p.groups[0].slides.insert(0, opening);
        let start = |p: &Presentation| Show::new(&base.lib, Arc::new(p.clone()), 1);
        let screen = &base.lib.screens[0];
        let mut s = start(&p);
        assert!(s.screen_background(screen).0.is_some());
        let mut card = model::CardDisplay::default();
        card.look.directions.push(model::SongDirection {
            scene: "off".into(),
            ..Default::default()
        });
        s.set_item_preset(None, Some(&card));
        s.go(0, 1.);
        assert!(s.screen_background(screen).0.is_none());
        p.groups[0].slides[0].actions.push(Action::Clear {
            target: "background".into(),
        });
        assert!(start(&p).screen_background(screen).0.is_none());
        p.groups[0].slides[0].actions.clear();
        p.groups[0].slides[0].label = "Blank".into();
        assert!(start(&p).screen_background(screen).0.is_some());
        p.library = "Other".into();
        assert!(start(&p).screen_background(screen).0.is_none());
        p.library = "SING".into();
        p.groups[0].slides[1].enabled = false;
        p.groups[1].slides[0].enabled = false;
        assert!(start(&p).screen_background(screen).0.is_none());
    }

    #[test]
    fn the_background_of_a_song_stays_whatever_the_text_does() {
        let base = show();
        let mut p = (*base.presentation).clone();
        // An instrumental slide in the middle and one with a transition of its own.
        let blank = Slide { id: "blank".into(), enabled: true, ..Default::default() };
        p.groups[0].slides.push(blank);
        p.groups[1].slides[0].transition = Some(model::Transition { name: "Push".into(), duration: 0.5, direction: None });
        let still = |entrance| Some(model::TextMotion { entrance, ..Default::default() });
        for chosen in [None, Some("latar:laut-tenang")] {
            let shown = |edit: &dyn Fn(&mut model::Look)| {
                let mut s = Show::new(&base.lib, Arc::new(p.clone()), 1);
                let mut card = model::CardDisplay::default();
                if let Some(scene) = chosen {
                    card.look.directions.push(model::SongDirection { scene: scene.into(), ..Default::default() });
                }
                edit(&mut card.look);
                s.set_item_preset(None, Some(&card));
                (0..3).map(|i| {
                    s.go(i, i as f64 * 3.);
                    s.screen_background(&base.lib.screens[0]).0.map(str::to_owned)
                }).collect::<Vec<_>>()
            };
            let plain = shown(&|_| {});
            assert!(plain.iter().all(|b| b.is_some() && *b == plain[0]), "{plain:?}");
            if chosen.is_some() { assert_eq!(plain[0].as_deref(), chosen); }
            assert_eq!(shown(&|l| l.entrance = Entrance::Off), plain, "no text animation on the card");
            assert_eq!(shown(&|l| l.screens.push(model::ScreenLook {
                screen_id: "led".into(), foreground: true, background: true,
                design: Some(model::ScreenDesign { motion: still(Entrance::Off), ..Default::default() }), ..Default::default()
            })), plain, "on one screen");
            assert_eq!(shown(&|l| for id in ["Verse", "Chorus"] {
                l.slide_motions.push(model::SlideMotion {
                    screen_id: "led".into(), slide_id: id.into(), motion: still(Entrance::Off).unwrap(),
                });
            }), plain, "on the slides");
            assert_eq!(shown(&|l| l.directions.push(model::SongDirection {
                screen_id: "led".into(), profile: 11, ..Default::default()
            })), plain, "no automatic motion");
        }

        // A logo beside the words is not a background. A picture of the whole slide is.
        let mut p = (*base.presentation).clone();
        let slide = p.groups[0].slides[0].clone();
        let with = |p: &mut Presentation, rect| {
            p.groups[0].slides[0].size = [1920., 1080.];
            p.groups[0].slides[0].elements = slide.elements.iter().cloned().chain([ModelElement::Image {
                name: String::new(), rect, path: "logo.png".into(), opacity: 1., group: String::new(),
            }]).collect();
            Show::new(&base.lib, Arc::new(p.clone()), 1).screen_background(&base.lib.screens[0]).0.is_some()
        };
        assert!(with(&mut p, [60., 60., 200., 200.]));
        assert!(!with(&mut p, [0., 0., 1920., 1080.]));
    }

    #[test]
    fn no_text_animation_can_be_the_default_of_all_lyrics() {
        let base = show();
        let look = Look { id: "1".into(), name: "Lirik".into(), lyric_default: true, entrance: Entrance::Off, ..Default::default() };
        let mut s = Show::new(&Library { screens: base.lib.screens.clone(), looks: vec![look], ..Default::default() },
            base.presentation.clone(), 1);
        // The card has a look of its own, with a background and nothing about the text.
        let mut card = model::CardDisplay::default();
        card.look.directions.push(model::SongDirection { scene: "latar:laut-tenang".into(), ..Default::default() });
        s.set_item_preset(None, Some(&card));
        s.go(1, 1.);
        assert_eq!(s.active_entrance(), Entrance::Off);
        assert!(s.animation.as_ref().unwrap().screens.is_empty(), "no mood of its own");
        assert_eq!(s.screen_background(&base.lib.screens[0]).0, Some("latar:laut-tenang"));
    }

    #[test]
    fn a_repeat_and_a_lyric_jump_use_the_arrangement_and_keep_their_own_outputs() {
        let mut s = show();
        let screens = s.lib.screens.clone();
        let automatic = s.song_outputs["led"].fallback.clone();
        assert!(background::ready(automatic.strip_prefix(background::PATH).unwrap()).is_some());
        assert_eq!(s.screen_background(&screens[0]).0, Some(automatic.as_str()));
        assert!(s.screen_background(&screens[1]).0.is_none());
        assert!(s.stage_entry(&screens[2], 0.1).is_none());
        let trans = |s: &Show, id, now| s.output_transition(Some(id), now, 720, true, true);
        assert_eq!(trans(&s, "broadcast", 0.3).1, 1.);
        assert!(trans(&s, "led", 0.1).1 < 1.);
        s.go(1, 3.);
        let chorus = s.song_outputs["led"].parts;
        let frozen = s.song_plans.clone().unwrap();
        s.go(2, 6.);
        s.go(3, 9.);
        assert_eq!((chorus, s.song_outputs["led"].parts), ([1., 0.], [1., 0.]));
        assert_eq!(s.song_outputs["led"].parts(2.), [1., 0.]);
        assert!(Arc::ptr_eq(&frozen, s.song_plans.as_ref().unwrap()));
        let mut card = model::CardDisplay::default();
        card.look.directions.push(model::SongDirection {
            screen_id: "led".into(),
            slide_id: "Chorus".into(),
            occurrence: 2,
            scene: "latar:laut-tenang".into(),
            accent: Some(6),
            phrase: "tangan".into(),
            continuity: Some(4),
            motion: Some(model::TextMotion {
                entrance: Entrance::Words,
                ..Default::default()
            }),
            ..Default::default()
        });
        s.set_item_preset(None, Some(&card));
        s.go(1, 10.);
        assert_eq!(s.screen_background(&screens[0]).0, Some(automatic.as_str()));
        s.go(3, 11.);
        assert_eq!(s.screen_background(&screens[0]).0, Some("latar:laut-tenang"));
        let lyric = s.song_outputs["led"].lyric.as_ref().unwrap();
        assert_eq!(
            (&*lyric.phrase, lyric.accent, lyric.continuity),
            ("tangan", 6, 0)
        );
        assert!(s.song_outputs["broadcast"].lyric.is_none());
        s.go(2, 12.);
        s.go(3, 13.);
        assert_eq!(s.song_outputs["led"].lyric.as_ref().unwrap().continuity, 4);
        s.set_item_background(Some("custom.mp4".into()));
        assert_eq!(s.screen_background(&screens[0]).0, Some("custom.mp4"));
        s.clear(Layer::Background, 14.);
        assert!(s.screen_background(&screens[0]).0.is_none());
        s.go(0, 15.);
        assert!(s.screen_background(&screens[0]).0.is_none());
    }
}
