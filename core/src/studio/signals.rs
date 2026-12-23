//! Mixer observations only. Never route, key, switch or play a sound here.
use super::*;
use base64::{Engine as _, engine::general_purpose::STANDARD};

#[derive(Clone, Copy, Default, Debug, PartialEq)]
pub struct Trace {
    pub program: Option<bool>,
    pub hidden: bool,
    pub occluded: bool,
    pub muted: Option<bool>,
    pub audio: Option<bool>,
}

fn invisible(transform: &Value) -> bool {
    let zero = |k: &str| transform[k].as_f64() == Some(0.);
    let crop = |size: &str, a: &str, b: &str| {
        transform[size].as_u64().is_some_and(|size| {
            size > 0
                && transform[a]
                    .as_u64()
                    .unwrap_or_default()
                    .saturating_add(transform[b].as_u64().unwrap_or_default())
                    >= size
        })
    };
    zero("scaleX")
        || zero("scaleY")
        || zero("opacity")
        || crop("sourceWidth", "cropLeft", "cropRight")
        || crop("sourceHeight", "cropTop", "cropBottom")
}

fn transparent(data: &Value) -> bool {
    data["filters"].as_array().is_some_and(|items| {
        items.iter().any(|f| {
            let options = &f["filterSettings"];
            f["filterEnabled"] == true
                && f["filterKind"]
                    .as_str()
                    .is_some_and(|s| s.starts_with("color_filter"))
                && (options["opacity"].as_f64() == Some(0.)
                    || options["opacity_value"].as_f64() == Some(0.))
        })
    })
}

// Bound both depth and requests. Unknown branches cannot prove absence.
// Visiting the same group through a visible parent can override a hidden path.
fn graph(
    root: &str,
    mut get: impl FnMut(&str, bool) -> Option<Value>,
) -> (HashMap<String, Trace>, bool) {
    let mut queue = VecDeque::from([(root.to_owned(), false, false, false)]);
    let mut seen = std::collections::HashSet::new();
    let mut result = HashMap::<String, Trace>::new();
    let mut complete = !root.is_empty();
    while let Some((scene, group, hidden, covered)) = queue.pop_front() {
        if scene.is_empty() || seen.len() >= 8 {
            complete = false;
            break;
        }
        if !seen.insert((scene.clone(), group, hidden, covered)) {
            continue;
        }
        let response = get(&scene, group);
        let Some(items) = response.as_ref().and_then(|v| v["sceneItems"].as_array()) else {
            complete = false;
            continue;
        };
        for item in items {
            let (Some(name), Some(enabled)) = (
                item["sourceName"].as_str(),
                item["sceneItemEnabled"].as_bool(),
            ) else {
                complete = false;
                continue;
            };
            let hidden = hidden || !enabled;
            let occluded = covered || invisible(&item["sceneItemTransform"]);
            let group = item["isGroup"] == true;
            if group || item["sourceType"] == "OBS_SOURCE_TYPE_SCENE" {
                if queue.len() >= 16 {
                    complete = false;
                    continue;
                }
                queue.push_back((name.to_owned(), group, hidden, occluded));
            }
            let entry = result.entry(name.to_owned()).or_default();
            if entry.program != Some(true) {
                *entry = Trace {
                    program: Some(!hidden && !occluded),
                    hidden,
                    occluded,
                    ..Default::default()
                };
            }
        }
    }
    (result, complete)
}

impl ObsClient {
    pub(super) fn observe(&mut self, obs: &mut Obs) {
        obs.paths.clear();
        if obs.ndi.is_empty() || obs.program.is_empty() {
            return;
        }
        let started = Instant::now();
        let spare = || started.elapsed() < Duration::from_millis(650);
        let (mut paths, complete) = graph(&obs.program, |name, group| {
            if !spare() {
                return None;
            }
            self.read(
                if group {
                    "GetGroupSceneItemList"
                } else {
                    "GetSceneItemList"
                },
                json!({"sceneName":name}),
            )
            .ok()
        });
        for src in obs
            .ndi
            .iter()
            .filter(|s| s.source().contains(" (myPresenter "))
            .take(12)
        {
            let mut trace = paths.remove(&src.name).unwrap_or_default();
            if complete && trace.program.is_none() {
                trace.program = Some(false);
            }
            if !complete && trace.program == Some(false) {
                trace.program = None;
                trace.hidden = false;
                trace.occluded = false;
            }
            if spare()
                && trace.program == Some(true)
                && self
                    .read("GetSourceFilterList", json!({"sourceName":src.name}))
                    .is_ok_and(|v| transparent(&v))
            {
                trace.occluded = true;
                trace.program = Some(false);
            }
            if spare() {
                trace.muted = self
                    .read("GetInputMute", json!({"inputName":src.name}))
                    .ok()
                    .and_then(|v| v["inputMuted"].as_bool());
                if spare()
                    && trace.muted == Some(false)
                    && self
                        .read("GetInputVolume", json!({"inputName":src.name}))
                        .is_ok_and(|v| v["inputVolumeMul"].as_f64() == Some(0.))
                {
                    trace.muted = Some(true);
                }
            }
            obs.paths.insert(src.name.clone(), trace);
        }
        let current = spare()
            .then(|| self.read("GetCurrentProgramScene", Value::Null).ok())
            .flatten()
            .and_then(|v| v["currentProgramSceneName"].as_str().map(str::to_owned));
        if current.as_deref() != Some(&obs.program) {
            obs.paths.clear();
            if let Some(scene) = current {
                obs.program = scene;
            }
        }
    }

    pub(super) fn source_capture(&mut self, program: &str, source: &str) -> Option<Vec<u8>> {
        let current = |c: &mut Self| {
            c.read("GetCurrentProgramScene", Value::Null)
                .ok()
                .is_some_and(|v| v["currentProgramSceneName"] == program)
        };
        if program.is_empty() || !current(self) {
            return None;
        }
        let value = self.read("GetSourceScreenshot", json!({
            "sourceName":source, "imageFormat":"jpg", "imageWidth":480, "imageCompressionQuality":70
        })).ok()?;
        let (_, encoded) = value["imageData"].as_str()?.split_once(',')?;
        if encoded.len() > 320_000 || !current(self) {
            return None;
        }
        let bytes = STANDARD.decode(encoded).ok()?;
        let image =
            image::ImageReader::with_format(std::io::Cursor::new(&bytes), image::ImageFormat::Jpeg);
        let (w, h) = image.into_dimensions().ok()?;
        (w <= 640 && h <= 960).then_some(bytes)
    }
}

impl Studio {
    pub(super) fn program_return(&mut self, report: &mut pb::HealthReport) {
        if self
            .probe
            .latest()
            .is_some_and(|b| b.stale || b.frame_budget_us > 0 && b.work_p99_us >= b.frame_budget_us)
        {
            return;
        }
        let Some(src) = report
            .sources
            .iter_mut()
            .find(|s| s.app() == App::Obs && s.reachable)
        else {
            return;
        };
        if let Some(obs) = self.obs.as_mut()
            && let Some(jpeg) = obs.source_capture(&src.program, &src.program)
        {
            src.return_jpeg = jpeg;
        }
    }
}

pub(super) fn paths(scan: &Scan, app: App) -> Vec<pb::SignalPath> {
    let mut rows = Vec::new();
    let own = &scan.own;
    let mut add = |screen: &Screen, input: &str, matched: bool, trace: Trace| {
        let sent = scan.receivers.iter().find(|o| o.screen_id == screen.id);
        let keyed = own.looks.iter().any(|l| {
            l.screens
                .iter()
                .any(|s| s.screen_id == screen.id && s.foreground && !s.background)
        });
        rows.push(pb::SignalPath {
            screen_id: screen.id.clone(),
            input: input.to_owned(),
            source: full_name(&own.host, screen).unwrap_or_default(),
            wrong_host: !matched && !input.is_empty(),
            in_program: trace.program,
            hidden: trace.hidden,
            occluded: trace.occluded,
            muted: trace.muted,
            audio_detected: trace.audio,
            alpha_mismatch: keyed.then_some(!screen.alpha),
            sender_observed: sent.is_some(),
            receivers: sent.map_or(0, |s| s.receivers),
            tally: sent.is_some_and(|s| s.program),
            preview: sent.is_some_and(|s| s.preview),
            audio_gap: sent.is_some_and(|s| s.recent_audio_gap > 0),
            video_overrun_permille: sent.map_or(0, |s| s.video_overrun_permille),
            last_video_ms: sent.and_then(|s| s.last_video_ms),
            pending_video_ms: sent.and_then(|s| s.pending_video_ms),
            ..Default::default()
        });
    };
    for screen in own.screens.iter().filter(|s| sender(s).is_some()) {
        let mut found = false;
        if app == App::Obs
            && let Some(Ok(obs)) = &scan.obs
        {
            for src in &obs.ndi {
                if let Some((s, kind)) = screen_for(own, src.source())
                    && s.id == screen.id
                {
                    add(
                        screen,
                        &src.name,
                        matches!(kind, Match::Ours),
                        obs.paths.get(&src.name).copied().unwrap_or_default(),
                    );
                    found = true;
                }
            }
        }
        if app == App::Vmix
            && let Some(Ok(v)) = &scan.vmix
        {
            for i in v
                .inputs
                .iter()
                .filter(|i| i.kind.eq_ignore_ascii_case("NDI"))
            {
                if let Some((s, kind)) = screen_for(own, &i.title)
                    && s.id == screen.id
                {
                    add(
                        screen,
                        &i.title,
                        matches!(kind, Match::Ours),
                        Trace {
                            program: (!i.key.is_empty() && v.active > 0).then(|| v.on_air(&i.key)),
                            muted: i.muted,
                            audio: i.audio,
                            ..Default::default()
                        },
                    );
                    found = true;
                }
            }
        }
        if !found {
            add(screen, "", false, Trace::default());
        }
    }
    rows
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn parent_visibility_and_zero_opacity_are_not_a_camera_cut() {
        let item =
            |name: &str, visible: bool| json!({"sourceName":name, "sceneItemEnabled":visible});
        let read = |parent, scale| {
            graph("main", |scene, group| {
                if scene == "main" {
                    let mut nested = item("sub", parent);
                    nested["isGroup"] = json!(true);
                    Some(json!({"sceneItems":[nested]}))
                } else {
                    assert!(group);
                    let mut ndi = item("words", true);
                    ndi["sceneItemTransform"] = json!({"scaleY":scale});
                    Some(json!({"sceneItems":[ndi]}))
                }
            })
        };
        assert!(read(false, 1.).0["words"].hidden);
        assert!(read(true, 0.).0["words"].occluded);
        assert_eq!(read(true, 1.).0["words"].program, Some(true));
        assert!(!graph("main", |_, _| None).1);
        assert!(transparent(
            &json!({"filters":[{"filterEnabled":true,"filterKind":"color_filter_v2",
                                                  "filterSettings":{"opacity":0}}]})
        ));
        assert!(invisible(
            &json!({"sourceWidth":1280,"cropLeft":1100,"cropRight":180})
        ));
    }
}
