//! A local, operator-initiated test. No routing commands or audio. Only a
//! single NDI receiver with preview tally may get the two numbered frames.
use super::*;
use std::sync::atomic::{AtomicBool, Ordering};

#[derive(Default)]
pub(crate) struct Preview {
    armed: AtomicBool,
    current: Mutex<Option<Test>>,
}

struct Test {
    screen: Screen,
    until: Instant,
    image: Arc<Vec<u8>>,
}

impl Preview {
    pub(crate) fn cancel(&self) {
        self.armed.store(false, Ordering::Release);
    }

    fn begin(&self, screen: &Screen, until: Instant, image: Arc<Vec<u8>>) {
        *self.current.lock().unwrap() = Some(Test {
            screen: screen.clone(),
            until,
            image,
        });
        self.armed.store(true, Ordering::Release);
    }

    pub(crate) fn image(
        &self,
        screen: &Screen,
        allowed: impl FnOnce() -> bool,
    ) -> Option<Arc<Vec<u8>>> {
        if !self.armed.load(Ordering::Acquire) {
            return None;
        }
        let current = self.current.try_lock().ok()?;
        let test = current.as_ref()?;
        if test.screen.id != screen.id {
            return None;
        }
        if &test.screen != screen || Instant::now() >= test.until || !allowed() {
            self.cancel();
            return None;
        }
        Some(test.image.clone())
    }
}

fn render(screen: &Screen, code: u16, second: bool) -> Arc<Vec<u8>> {
    let (w, h) = (screen.width as usize, screen.height as usize);
    let digits = if second {
        [6u8, 1, 7, 4, 7]
    } else {
        [2u8, 6, 2, 2, 7]
    };
    let mut data = vec![128; w * h * 2];
    for (y, row) in data.chunks_exact_mut(w * 2).enumerate() {
        let r = y * 10 / h;
        for (x, pixel) in row.chunks_exact_mut(2).enumerate() {
            let col = x * 16 / w;
            let lit = if r <= 2 {
                code & (1 << col) != 0
            } else if (4..9).contains(&r) && (6..9).contains(&col) {
                digits[r - 4] & (4 >> (col - 6)) != 0
            } else {
                false
            };
            pixel[1] = if lit { 220 } else { 36 };
        }
    }
    Arc::new(data)
}

fn matches(jpeg: &[u8], code: u16) -> bool {
    let Ok(image) = image::load_from_memory_with_format(jpeg, image::ImageFormat::Jpeg) else {
        return false;
    };
    let image = image.to_luma8();
    (0..16).all(|n| {
        let value = image.get_pixel((2 * n + 1) * image.width() / 32, image.height() / 6)[0];
        if code & (1 << n) != 0 {
            value > 165
        } else {
            value < 90
        }
    })
}

impl Studio {
    fn profile(&self, p: &pb::SignalPath) -> Option<String> {
        let own = &self.scan.own;
        let s = own.screens.iter().find(|s| s.id == p.screen_id)?;
        let obs = self.scan.obs.as_ref()?.as_ref().ok()?;
        let input = obs
            .ndi
            .iter()
            .find(|i| i.name == p.input && i.source() == p.source)?;
        Some(format!(
            "{:?}",
            (
                self.obs_session,
                own.rate,
                s.width,
                s.height,
                s.alpha,
                s.premultiplied_alpha,
                &s.output,
                &p.source,
                &input.name,
                obs.fps,
                &input.settings
            )
        ))
    }

    fn safe(&self, path: &pb::SignalPath) -> bool {
        let Some(Ok(o)) = &self.scan.obs else {
            return false;
        };
        let Some(screen) = self.own.screens.iter().find(|s| s.id == path.screen_id) else {
            return false;
        };
        !self.probe.is_live()
            && !o.streaming
            && !o.recording
            && !o.reconnecting
            && !o.program.is_empty()
            && path.receivers == 1
            && !path.tally
            && path.preview
            && path.in_program == Some(false)
            && path.last_video_ms.is_some_and(|n| n <= 1500)
            && !path.wrong_host
            && !path.hidden
            && !path.occluded
            && !self.scan.receivers.iter().any(|p| p.program)
            && self.scan.vmix.as_ref().is_none_or(|r| {
                r.as_ref().is_ok_and(|v| {
                    v.streaming == Some(false)
                        && v.recording == Some(false)
                        && !v
                            .inputs
                            .iter()
                            .any(|i| i.title == path.source && v.on_air(&i.key))
                })
            })
            && o.ndi.iter().filter(|i| i.source() == path.source).count() == 1
            && screen.width >= 160
            && screen.height >= 90
            && screen.width % 2 == 0
            && screen.width <= 3840
            && screen.height <= 2160
            && self
                .scan
                .booth
                .as_ref()
                .is_some_and(|b| !b.stale && b.work_p99_us < b.frame_budget_us)
    }

    pub(super) fn expire_preview_proofs(&mut self) {
        if self.tested.is_empty() {
            return;
        }
        let mut proofs = std::mem::take(&mut self.tested);
        let paths = signals::paths(&self.scan, App::Obs);
        proofs.retain(|id, (profile, _)| {
            paths.iter().any(|p| {
                p.screen_id == *id
                    && p.receivers > 0
                    && !p.wrong_host
                    && self.profile(p).as_ref() == Some(profile)
            })
        });
        self.tested = proofs;
    }

    pub(super) fn preview_proofs(&self, paths: &mut [pb::SignalPath]) {
        for p in paths {
            if let Some(key) = self.profile(p) {
                p.can_test = self.safe(p);
                if let Some((profile, at)) = self.tested.get(&p.screen_id)
                    && profile == &key
                {
                    p.pattern_at_ms = *at;
                }
            }
        }
    }

    pub(super) fn test_signal(&mut self, id: String) -> Result<(), String> {
        self.read(true);
        let fail = || "Check OBS Preview and the NDI receiver before trying again.".to_owned();
        let Some(path) = signals::paths(&self.scan, App::Obs)
            .into_iter()
            .find(|p| p.screen_id == id && self.safe(p))
        else {
            return Err(fail());
        };
        let key = self.profile(&path).ok_or_else(fail)?;
        let screen = self
            .own
            .screens
            .iter()
            .find(|s| s.id == id)
            .ok_or_else(fail)?;
        let obs = self.obs.as_mut().ok_or_else(fail)?;
        let program = self
            .scan
            .obs
            .as_ref()
            .and_then(|o| o.as_ref().ok())
            .ok_or_else(fail)?
            .program
            .clone();
        self.tested.remove(&id);
        let mut bytes = [0; 2];
        getrandom::fill(&mut bytes).map_err(|_| fail())?;
        let code = u16::from_le_bytes(bytes) & 0x3fff | 0x4000;
        let frames = [render(screen, code, false), render(screen, !code, true)];
        let until = Instant::now() + Duration::from_millis(1800);
        let test = &self.probe.2;
        let verified = frames.into_iter().enumerate().all(|(n, frame)| {
            if self.probe.is_live()
                || Instant::now() >= until
                || n == 1 && !test.armed.load(Ordering::Acquire)
            {
                return false;
            }
            if !["GetStreamStatus", "GetRecordStatus"].iter().all(|cmd| {
                obs.read(cmd, Value::Null)
                    .is_ok_and(|v| v["outputActive"] == false)
            }) || !obs
                .read("GetCurrentProgramScene", Value::Null)
                .is_ok_and(|v| v["currentProgramSceneName"] == program)
            {
                return false;
            }
            if self.probe.is_live() || Instant::now() >= until {
                return false;
            }
            test.begin(screen, until, frame);
            for _ in 0..3 {
                std::thread::sleep(Duration::from_millis(190));
                if !test.armed.load(Ordering::Acquire) || Instant::now() >= until {
                    return false;
                }
                let Some(shot) = obs.source_capture(&program, &path.input) else {
                    return false;
                };
                if matches(&shot, if n == 0 { code } else { !code }) {
                    return true;
                }
            }
            false
        });
        let active = test.armed.swap(false, Ordering::AcqRel);
        *test.current.lock().unwrap() = None;
        if !active || !verified || self.probe.is_live() {
            return Err(fail());
        }
        self.read(true);
        let still_safe = signals::paths(&self.scan, App::Obs)
            .iter()
            .any(|p| p.screen_id == id && self.safe(p) && self.profile(p).as_ref() == Some(&key));
        if !still_safe {
            return Err(fail());
        }
        self.tested.insert(id, (key, now_ms() as u64));
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn preview_permission_follows_tally_session_and_actual_receiver() {
        let own = Own {
            host: "BOOTH".into(),
            screens: vec![Screen {
                id: "main".into(),
                output: "ndi:main".into(),
                name: "Screen".into(),
                width: 640,
                height: 360,
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut studio = Studio::new(Config::default(), own.clone(), Outputs::default(), None);
        let mut obs = Obs {
            program: "Camera".into(),
            ..Default::default()
        };
        obs.ndi.push(NdiSource {
            name: "Slides".into(),
            settings: json!({"ndi_source_name":"BOOTH (myPresenter Screen)"}),
            ..Default::default()
        });
        obs.paths.insert(
            "Slides".into(),
            Trace {
                program: Some(false),
                ..Default::default()
            },
        );
        studio.scan = Scan {
            own,
            obs: Some(Ok(obs)),
            booth: Some(pb::BoothHealth {
                frame_budget_us: 33333,
                ..Default::default()
            }),
            receivers: vec![pb::OutputState {
                screen_id: "main".into(),
                receivers: 1,
                preview: true,
                last_video_ms: Some(21),
                ..Default::default()
            }],
            ..Default::default()
        };
        let path = signals::paths(&studio.scan, App::Obs).remove(0);
        assert!(studio.safe(&path));
        studio.probe.set_live(true);
        assert!(!studio.safe(&path));
        studio.probe.set_live(false);
        assert!(!studio.safe(&pb::SignalPath {
            in_program: None,
            ..path.clone()
        }));
        assert!(!studio.safe(&pb::SignalPath {
            receivers: 2,
            ..path.clone()
        }));
        studio.scan.receivers[0].program = true;
        assert!(!studio.safe(&path));
        studio.scan.receivers[0].program = false;
        studio.scan.vmix = Some(Ok(parse_vmix(
            r#"<vmix><streaming>false</streaming><recording>false</recording>
            <inputs><input type="NDI" key="ab" title="NDI BOOTH (myPresenter Screen)" number="1"
            muted="True" meterF1="0.3" /></inputs><active>1</active></vmix>"#,
        )
        .unwrap()));
        let vmix = signals::paths(&studio.scan, App::Vmix).remove(0);
        assert_eq!(
            (vmix.in_program, vmix.muted, vmix.audio_detected),
            (Some(true), Some(true), Some(true))
        );
        assert!(!studio.safe(&path));
        studio.scan.vmix = None;
        studio
            .tested
            .insert(path.screen_id.clone(), (studio.profile(&path).unwrap(), 96));
        studio.expire_preview_proofs();
        assert_eq!(studio.tested.len(), 1);
        studio.scan.receivers[0].receivers = 0;
        studio.expire_preview_proofs();
        studio.scan.receivers[0].receivers = 1;
        assert!(studio.tested.is_empty());
    }

    #[test]
    fn only_a_matching_unchanged_preview_receives_a_distinct_pair() {
        let probe = crate::diagnostics::Probe::default();
        let screen = Screen {
            id: "words".into(),
            width: 640,
            height: 360,
            ..Default::default()
        };
        for code in [0x56d9u16, !0x56d9u16] {
            let pixels = render(&screen, code, code > 32767);
            let luma: Vec<_> = pixels.iter().copied().skip(1).step_by(2).collect();
            let mut jpg = Vec::new();
            jpeg_encoder::Encoder::new(&mut jpg, 70)
                .encode(&luma, 640, 360, jpeg_encoder::ColorType::Luma)
                .unwrap();
            assert!(matches(&jpg, code));
            assert!(!matches(&jpg, !code));
            probe
                .2
                .begin(&screen, Instant::now() + Duration::from_secs(1), pixels);
            assert!(probe.pattern(&screen, || true).is_some());
            probe.set_live(true);
            assert!(probe.pattern(&screen, || true).is_none());
            probe.set_live(false);
            assert!(probe.pattern(&screen, || true).is_none());
            probe.2.begin(
                &screen,
                Instant::now() + Duration::from_secs(1),
                render(&screen, code, false),
            );
            assert!(probe.pattern(&screen, || false).is_none());
            assert!(probe.pattern(&screen, || true).is_none());
        }
    }
}
