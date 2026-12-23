//! Prepare the public viewer off air. The browser and share link never reach
//! the renderer. Each confirmed click has a still and, if it moved, a clip with the available slide audio.
use super::*;
use base64::{Engine as _, engine::general_purpose::STANDARD};
use serde_json::{Value, json};
use std::{
    fs,
    net::TcpStream,
    process::{Child, Command, Stdio},
    time::{Duration, Instant},
};
use tungstenite::{Message, WebSocket};
use url::Url;

const LINK: &str = "Canva: link";
const BROWSER: &str = "Canva: browser";
pub(super) const VIEWER: &str = "Canva: viewer";
const STORAGE: &str = "Canva: storage";
const LIMIT: &str = "Canva: limit";
const HEIGHT: u32 = 1080;
const MAX_PAGES: u64 = 150;
const MAX_STEPS: usize = 250;

// A manual refresh can join an automatic refresh already in progress.
// Keep only the last observation. Never hold the lock during capture or I/O.
#[derive(Clone)]
pub(super) struct Progress(Arc<Mutex<Observers>>);

struct Observers {
    last: pb::DeckProgress,
    clients: Vec<DeckUpdates>,
    server: Option<fn(u32, u32)>,
}

impl Default for Progress {
    fn default() -> Self {
        Self(Arc::new(Mutex::new(Observers {
            last: pb::DeckProgress { phase: Phase::CanvaQueued as i32, ..Default::default() },
            clients: vec![], server: None,
        })))
    }
}

impl Progress {
    pub(super) fn reporting(report: fn(u32, u32)) -> Self {
        let progress = Self::default();
        progress.0.lock().unwrap().server = Some(report);
        progress
    }

    pub(super) fn transfer(&self, done: u32) {
        self.update(|p| {
            p.phase = Phase::CanvaSlides as i32;
            p.completed = done;
            p.total = 100;
        });
    }

    pub(super) fn received(&self) -> u32 {
        self.0.lock().map_or(0, |v| v.last.completed)
    }

    pub(super) fn watch(&self, client: DeckUpdates) {
        if let Ok(mut state) = self.0.lock() {
            client.send(state.last.clone());
            state.clients.push(client);
        }
    }

    fn update(&self, update: impl FnOnce(&mut pb::DeckProgress)) {
        if let Ok(mut state) = self.0.lock() {
            update(&mut state.last);
            for client in &state.clients {
                client.send(state.last.clone());
            }
        }
    }

    pub(super) fn phase(&self, phase: Phase) {
        self.update(|p| p.phase = phase as i32);
    }

    fn captured(&self, first_build: bool) -> Result<(), &'static str> {
        let mut state = self.0.lock().map_err(|_| VIEWER)?;
        let p = &mut state.last;
        if p.canva_steps >= MAX_STEPS as u32 { return Err(LIMIT); }
        p.phase = Phase::CanvaSlides as i32;
        p.canva_steps += 1;
        if first_build { p.completed += 1; }
        if let Some(report) = state.server { report(state.last.completed, state.last.total); }
        for client in &state.clients { client.send(state.last.clone()); }
        Ok(())
    }

    pub(super) fn saved(&self, pages: u64, total: u64, steps: usize) {
        if let Some(report) = self.0.lock().ok().and_then(|state| state.server) {
            report(pages as u32, total as u32);
        }
        self.update(|p| {
            p.phase = Phase::CanvaSlides as i32;
            p.completed = pages as u32;
            p.total = total as u32;
            p.canva_steps = steps as u32;
        });
    }
}

pub(crate) fn valid_request(r: &pb::ImportDeck) -> bool {
    !r.refresh_canva && r.library == "PPT"
        && r.path.is_empty()
        && r.source_id.is_empty()
        && r.fonts.is_empty()
        && r.styles.is_empty() && r.page_edits.is_empty() && r.paragraphs.is_empty() && r.moves.is_empty() && r.inserts.is_empty() && r.removals.is_empty() && r.edit_card.is_none() && r.source_revision == 0 && r.edit_base == 0
        && parse(&r.canva_url).is_ok()
}

pub(crate) fn parse(raw: &str) -> Result<Url, &'static str> {
    if raw.len() > 2048 || raw.contains(['\\', '\n', '\r']) {
        return Err(LINK);
    }
    let mut url = Url::parse(raw).map_err(|_| LINK)?;
    if url.scheme() != "https" || url.port().is_some() || !url.username().is_empty() || url.password().is_some() {
        return Err(LINK);
    }
    let component = |s: &str| {
        (1..=128).contains(&s.len())
            && s.bytes()
                .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_'))
    };
    let segments = url.path().trim_matches('/').split('/').collect::<Vec<_>>();
    match (url.host_str(), segments.as_slice()) {
        (Some("canva.link"), [slug]) if component(slug) => (),
        (Some("www.canva.com"), ["design", id, token, "view"]) if component(id) && component(token) => (),
        _ => return Err(LINK),
    }
    url.set_fragment(None);
    url.set_query(None);
    Ok(url)
}

pub(super) fn resolve(raw: &str) -> Result<Url, &'static str> {
    let url = parse(raw)?;
    if url.host_str() != Some("canva.link") {
        return Ok(url);
    }
    // Validate the destination before allowing the browser to visit it.
    let response = super::import_agent().get(url.as_str()).config()
        .timeout_global(Some(Duration::from_secs(12)))
        .build().call().map_err(|_| VIEWER)?;
    let target = parse(
        response
            .headers()
            .get("location")
            .and_then(|v| v.to_str().ok())
            .ok_or(LINK)?,
    )?;
    if target.host_str() != Some("www.canva.com") {
        return Err(LINK);
    }
    Ok(target)
}

pub(crate) fn page_number(slide: &Slide) -> Option<u32> {
    if !slide.id.starts_with("canva-") {
        return None;
    }
    slide.label.split('.').next()?.parse().ok()
}

/// The file ordinal is specific to this recording. Stable slide IDs can be
/// much older than the current recording after an insertion in Canva.
pub(super) fn recording_step(slide: &Slide) -> Option<usize> {
    if let Some(Element::Image { path, .. }) = slide.elements.first()
        && let Some(n) = Path::new(path).file_stem().and_then(|s| s.to_str()?.parse().ok()) {
        return Some(n);
    }
    slide.id.rsplit_once("-s")?.1.parse().ok()
}

/// A recorded entrance may include pixels from the preceding step.
pub(crate) fn plays_after(slide: &Slide, previous: Option<&Slide>) -> bool {
    if page_number(slide).is_none() {
        return true;
    }
    let Some((deck, _)) = slide.id.rsplit_once("-s") else {
        return false;
    };
    if recording_step(slide) == Some(1) && slide.label == "1" && previous.is_none_or(|s| !s.id.starts_with(deck)) {
        return true;
    }
    let Some(prev) = previous else { return false; };
    prev.id.rsplit_once("-s").is_some_and(|(old, _)| old == deck)
        && recording_step(slide).zip(recording_step(prev))
            .is_some_and(|(n, p)| n.checked_sub(1) == Some(p))
}

struct Browser {
    child: Child,
    profile: PathBuf,
}

impl Drop for Browser {
    fn drop(&mut self) {
        for _ in 0..15 {
            if self.child.try_wait().ok().flatten().is_some() {
                break;
            }
            std::thread::sleep(Duration::from_millis(30));
        }
        let _ = self.child.kill();
        let _ = self.child.wait();
        let _ = fs::remove_dir_all(&self.profile);
    }
}

#[cfg(windows)]
fn browsers() -> Vec<PathBuf> {
    ["ProgramFiles", "ProgramFiles(x86)", "LocalAppData"]
        .into_iter()
        .filter_map(std::env::var_os)
        .flat_map(|dir| {
            [
                r"Google\Chrome\Application\chrome.exe",
                r"Microsoft\Edge\Application\msedge.exe",
            ]
            .map(|path| PathBuf::from(&dir).join(path))
        })
        .collect()
}
#[cfg(target_os = "macos")]
fn browsers() -> Vec<PathBuf> {
    [PathBuf::from("/Applications")].into_iter()
        .chain(std::env::home_dir().map(|p| p.join("Applications")))
        .flat_map(|dir| ["Google Chrome", "Microsoft Edge", "Chromium"]
            .map(|app| dir.join(format!("{app}.app/Contents/MacOS/{app}"))))
        .collect()
}

#[cfg(not(any(windows, target_os = "macos")))]
fn browsers() -> Vec<PathBuf> {
    vec!["google-chrome".into(), "chromium".into()]
}

type Frames = Vec<(i64, Vec<u8>)>;

/// Use the first capture as the origin, so rounding errors never accumulate.
/// A quarter tick absorbs compositor jitter (e.g. 16, 17, 17 ms at 60 Hz).
/// Slower sources leave gaps. Never fill them with duplicate JPEGs.
fn capture_tick(rate: FrameRate, elapsed_ms: i64) -> i64 {
    let (n, d) = rate.ratio();
    let scaled = i128::from(elapsed_ms) * i128::from(n);
    ((scaled + 250 * i128::from(d)) / (1000 * i128::from(d))) as i64
}

struct Viewer {
    ws: WebSocket<TcpStream>,
    _browser: Browser,
    deadline: Instant,
    frames: Frames,
    rate: FrameRate,
    bytes: Arc<std::sync::atomic::AtomicUsize>,
    audio: Vec<u8>,
    review: bool,
    inspect: &'static str,
}

impl Viewer {
    fn open(url: &Url, id: &str, rate: FrameRate) -> Result<Self, &'static str> {
        let profile = std::env::temp_dir().join(format!("mypresenter-{id}-{:016x}", super::unique("browser", 0)));
        fs::create_dir(&profile).map_err(|_| STORAGE)?;
        let child = browsers()
            .into_iter()
            .find_map(|exe| {
                let mut command = Command::new(exe);
                // On a headless Linux booth or worker, the first regular
                // profile request can wait 25 s for a desktop keyring.
                #[cfg(target_os = "linux")]
                command.arg("--incognito");
                #[cfg(windows)]
                {
                    use std::os::windows::process::CommandExt;
                    command.creation_flags(0x08000000);
                }
                command
                    .args([
                        "--headless",
                        "--lang=en-US",
                        "--no-first-run",
                        "--no-default-browser-check",
                        "--remote-debugging-port=0",
                        "--mute-audio",
                        "--disable-extensions",
                        "--disable-sync",
                        "--disable-background-networking",
                        "--window-size=1920,1080",
                    ])
                    .arg(format!("--user-data-dir={}", profile.display()))
                    .arg("about:blank")
                    .stdin(Stdio::null())
                    .stdout(Stdio::null())
                    .stderr(Stdio::null())
                    .spawn()
                    .ok()
            })
            .ok_or_else(|| {
                let _ = fs::remove_dir(&profile);
                BROWSER
            })?;
        let mut browser = Browser { child, profile };
        let start = Instant::now();
        let port: u16 = loop {
            if let Ok(data) = fs::read_to_string(browser.profile.join("DevToolsActivePort"))
                && let Some(port) = data.lines().next().and_then(|s| s.parse().ok())
            {
                break port;
            }
            if browser.child.try_wait().ok().flatten().is_some() || start.elapsed().as_secs() >= 12 {
                return Err(BROWSER);
            }
            std::thread::sleep(Duration::from_millis(80));
        };
        let agent: ureq::Agent = ureq::Agent::config_builder()
            .proxy(None)
            .max_redirects(0)
            .timeout_global(Some(Duration::from_secs(4)))
            .build()
            .into();
        let host = format!("127.0.0.1:{port}");
        let list = agent
            .get(&format!("http://{host}/json/list"))
            .call()
            .map_err(|_| BROWSER)?
            .body_mut()
            .read_to_string()
            .map_err(|_| BROWSER)?;
        let tabs: Vec<Value> = serde_json::from_str(&list).map_err(|_| BROWSER)?;
        let target = tabs
            .iter()
            .find(|t| t["type"] == "page" && t["url"] == "about:blank")
            .and_then(|t| t["id"].as_str())
            .filter(|s| s.bytes().all(|b| b.is_ascii_hexdigit()))
            .ok_or(BROWSER)?;
        let stream = TcpStream::connect(&host).map_err(|_| BROWSER)?;
        // Acknowledge the browser's frame immediately, even during short polling intervals.
        stream.set_nodelay(true).map_err(|_| BROWSER)?;
        stream
            .set_read_timeout(Some(Duration::from_secs(8)))
            .map_err(|_| BROWSER)?;
        stream
            .set_write_timeout(Some(Duration::from_secs(3)))
            .map_err(|_| BROWSER)?;
        let (ws, _) =
            tungstenite::client(format!("ws://{host}/devtools/page/{target}"), stream).map_err(|_| BROWSER)?;
        let mut viewer = Viewer {
            ws,
            _browser: browser,
            deadline: start + Duration::from_secs(274),
            frames: vec![], rate,
            bytes: Arc::default(),
            audio: vec![],
            review: false,
            inspect: include_str!("canva_viewer.js"),
        };
        viewer.call("Browser.setDownloadBehavior", json!({"behavior":"deny"}))?;
        viewer.call(
            "Emulation.setDeviceMetricsOverride",
            json!({"width":WIDTH,"height":HEIGHT,"deviceScaleFactor":1,"mobile":false}),
        )?;
        // Opening the viewer includes the first remote HTTP response.
        // Keep the shorter deadline for all subsequent local CDP commands.
        viewer.ws.get_mut().set_read_timeout(Some(Duration::from_secs(30))).map_err(|_| BROWSER)?;
        viewer.call("Page.navigate", json!({"url":url.as_str()}))?;
        viewer.ws.get_mut().set_read_timeout(Some(Duration::from_secs(8))).map_err(|_| BROWSER)?;
        Ok(viewer)
    }

    fn account(&self, n: usize) -> Result<(), &'static str> {
        if self.bytes.fetch_add(n, std::sync::atomic::Ordering::Relaxed) + n > 1024 * 1024 * 1024 {
            return Err(LIMIT);
        }
        Ok(())
    }

    fn send(&mut self, id: u32, method: &str, params: Value) -> Result<(), &'static str> {
        self.ws
            .send(Message::text(
                json!({"id":id,"method":method,"params":params}).to_string(),
            ))
            .map_err(|_| BROWSER)
    }

    fn call(&mut self, method: &str, params: Value) -> Result<Value, &'static str> {
        self.send(1, method, params)?;
        loop {
            if Instant::now() >= self.deadline {
                return Err(LIMIT);
            }
            let msg = self.ws.read().map_err(|_| BROWSER)?;
            let Message::Text(text) = msg else { continue };
            let mut reply: Value = serde_json::from_str(&text).map_err(|_| BROWSER)?;
            if reply["id"] == 1 {
                if reply.get("error").is_some() {
                    return Err(BROWSER);
                }
                return Ok(reply["result"].take());
            }
            if reply["method"] == "Page.screencastFrame" {
                let p = &reply["params"];
                self.send(2, "Page.screencastFrameAck", json!({"sessionId":p["sessionId"]}))?;
                let ms = (p["metadata"]["timestamp"].as_f64().ok_or(VIEWER)? * 1000.).round() as i64;
                // Acknowledge every update, but reject oversampling before
                // base64 decoding or counting the bytes against the deck.
                if let (Some((first, _)), Some((last, _))) = (self.frames.first(), self.frames.last())
                    && capture_tick(self.rate, ms.saturating_sub(*first))
                        <= capture_tick(self.rate, last.saturating_sub(*first))
                {
                    continue;
                }
                let data = STANDARD
                    .decode(p["data"].as_str().ok_or(VIEWER)?)
                    .map_err(|_| VIEWER)?;
                if self.frames.last().is_some_and(|(_, prev)| prev == &data) {
                    continue;
                }
                self.account(data.len())?;
                if self.frames.len() >= 1440 {
                    return Err(LIMIT);
                }
                self.frames.push((ms, data));
            }
        }
    }

    fn state(&mut self) -> Result<Value, &'static str> {
        let v = self.call(
            "Runtime.evaluate",
            json!({"expression": self.inspect,"returnByValue":true}),
        )?;
        Ok(v["result"]["value"].clone())
    }

    fn evaluate(&mut self, js: &str) -> Result<Value, &'static str> {
        let response = self.call("Runtime.evaluate", json!({
            "expression":js,"returnByValue":true,"awaitPromise":true,"userGesture":true
        }))?;
        Ok(response["result"]["value"].clone())
    }

    fn finish_media(&mut self) -> Result<(), &'static str> {
        let result = self.evaluate(r#"(() => {
            const c = window.__mpClip;
            delete window.__mpClip;
            if (!c) return null;
            const done = c.elements.every(e => e.ended && !e.error);
            for (const e of c.elements) e.pause();
            if (c.ctx) c.ctx.close();
            return {ok: done && !c.failed && (!c.ctx || c.audible), time:c.time, audio:c.chunks};
        })()"#)?;
        if result["ok"] != true {
            self.review = true;
            self.frames.clear();
            return Ok(());
        }
        if let Some(chunks) = result["audio"].as_array().filter(|c| !c.is_empty() && c.len() <= 492) {
            let time = result["time"].as_i64().ok_or(VIEWER)?;
            if let Some((first, _)) = self.frames.first() {
                let offset = (time - first).clamp(0, 2000) as usize;
                self.audio.resize(offset * 192, 0);
            }
            for chunk in chunks {
                let pcm = STANDARD.decode(chunk.as_str().ok_or(VIEWER)?).map_err(|_| VIEWER)?;
                if pcm.len() != 8192 { return Err(VIEWER); }
                self.audio.extend(pcm);
            }
            self.account(self.audio.len())?;
        }
        Ok(())
    }

    fn record(&mut self, advance: bool, progress: &Progress, from: u64) -> Result<(Value, Frames), &'static str> {
        self.frames.clear();
        self.audio.clear();
        self.review = false;
        self.call(
            "Page.startScreencast",
            json!({"format":"jpeg","quality":91,"maxWidth":WIDTH,"maxHeight":HEIGHT}),
        )?;
        if advance {
            for kind in ["keyDown", "keyUp"] {
                self.call(
                    "Input.dispatchKeyEvent",
                    json!({"type":kind,"key":"ArrowRight","code":"ArrowRight","windowsVirtualKeyCode":39}),
                )?;
            }
        }
        let start = Instant::now();
        let mut media = false;
        let mut changed = start;
        let mut count = 0;
        let mut moving = false;
        let mut stable = start;
        let mut heartbeat = start;
        // Let the browser time the next observation. Keep servicing the
        // screencast socket while waiting so the compositor never has to
        // wait for the next poll to receive its acknowledgement.
        let observe = format!("new Promise(resolve=>setTimeout(()=>resolve({}),38))", self.inspect);
        let state = loop {
            let state = self.evaluate(&observe)?;
            if state["ended"] == true {
                break state;
            }
            if heartbeat.elapsed() >= Duration::from_secs(2) {
                progress.update(|_| {});
                heartbeat = Instant::now();
            }
            if state["page"].is_null() {
                if start.elapsed() > Duration::from_secs(2) { return Err(VIEWER); }
                stable = Instant::now();
                continue;
            }
            if state["ready"] != true || state["page"] == from || state["moving"] == true {
                stable = Instant::now();
            }
            moving |= state["moving"] == true;
            if state["media"] == true && !media && state["ready"] == true {
                media = true;
                progress.phase(Phase::CanvaMedia);
                if self.evaluate(include_str!("canva_media.js"))? != true {
                    self.review = true;
                }
                continue;
            }
            if media && state["ready"] == true && (self.review || start.elapsed().as_secs() >= 22) {
                break state;
            }
            if self.frames.len() != count {
                count = self.frames.len();
                changed = Instant::now();
            }
            // Fast path only for a confirmed new page with all images and
            // fonts ready, no pending animation, and no stream of new pixels.
            // Click builds and media retain the full observation window.
            let new_page = advance && !media && !moving && state["page"].as_u64() == Some(from + 1);
            let static_page = new_page && (1..=2).contains(&count)
                && stable.elapsed() >= Duration::from_millis(200)
                && changed.elapsed() >= Duration::from_millis(150);
            let settled = start.elapsed() >= Duration::from_millis(950)
                && changed.elapsed() >= Duration::from_millis(if new_page { 260 } else { 440 })
                && state["moving"] != true;
            if state["ready"] == true && state["playing"] != true && (static_page || settled) {
                #[cfg(test)]
                println!("Page {} ready in {} ms, {count} frames, motion {moving}, media {media}",
                         state["page"], start.elapsed().as_millis());
                break state;
            }
            if start.elapsed().as_secs() >= if media { 23 } else if moving { 12 } else { 6 } {
                #[cfg(test)]
                println!(
                    "timeout page {:?} ready {:?} frames {count}",
                    state["page"], state["ready"]
                );
                return Err(VIEWER);
            }
        };
        self.call("Page.stopScreencast", json!({}))?;
        if media { self.finish_media()?; }
        Ok((state, std::mem::take(&mut self.frames)))
    }

    fn still(&mut self) -> Result<Vec<u8>, &'static str> {
        let shot = self.call("Page.captureScreenshot", json!({"format":"jpeg","quality":94}))?;
        let data = STANDARD
            .decode(shot["data"].as_str().ok_or(VIEWER)?)
            .map_err(|_| VIEWER)?;
        self.account(data.len())?;
        Ok(data)
    }
}

// The browser already encoded the frames. Mux them with their actual timing,
// without a second lossy encode or an external FFmpeg executable.
fn movie(path: &Path, frames: &Frames, audio: &[u8], rate: FrameRate) -> Result<(), ffmpeg_next::Error> {
    use ffmpeg_next as av;
    av::init()?;
    let mut out = av::format::output(path)?;
    let (n, d) = rate.ratio();
    let clock = av::Rational(d as i32, n as i32);
    {
        let mut stream = out.add_stream(av::encoder::find(av::codec::Id::None))?;
        stream.set_time_base(clock);
        stream.set_avg_frame_rate((clock.1, clock.0));
        // FFmpeg has no safe codec-parameter setters for a stream of pre-encoded JPEGs.
        unsafe {
            let p = stream.parameters().as_mut_ptr();
            (*p).codec_type = av::ffi::AVMediaType::AVMEDIA_TYPE_VIDEO;
            (*p).codec_id = av::ffi::AVCodecID::AV_CODEC_ID_MJPEG;
            (*p).width = WIDTH as i32;
            (*p).height = HEIGHT as i32;
        }
    }
    let samples = av::Rational(1, 48_000);
    if !audio.is_empty() {
        let mut stream = out.add_stream(av::encoder::find(av::codec::Id::None))?;
        stream.set_time_base(samples);
        // Web Audio provides packed signed 16-bit stereo at 48 kHz.
        unsafe {
            let p = stream.parameters().as_mut_ptr();
            (*p).codec_type = av::ffi::AVMediaType::AVMEDIA_TYPE_AUDIO;
            (*p).codec_id = av::ffi::AVCodecID::AV_CODEC_ID_PCM_S16LE;
            (*p).sample_rate = 48_000;
            (*p).bits_per_coded_sample = 16;
            (*p).block_align = 4;
            av::ffi::av_channel_layout_default(&mut (*p).ch_layout, 2);
        }
    }
    out.write_header()?;
    let scale = out.stream(0).ok_or(av::Error::StreamNotFound)?.time_base();
    for (i, (stamp, data)) in frames.iter().enumerate() {
        let mut packet = av::Packet::copy(data);
        packet.set_stream(0);
        packet.set_flags(av::packet::Flags::KEY);
        let tick = capture_tick(rate, *stamp - frames[0].0);
        let end = frames.get(i + 1).map_or(*stamp + 50, |next| next.0);
        packet.set_pts(Some(tick));
        packet.set_dts(Some(tick));
        packet.set_duration((capture_tick(rate, end - frames[0].0) - tick).max(1));
        packet.rescale_ts(clock, scale);
        packet.write_interleaved(&mut out)?;
    }
    if !audio.is_empty() {
        let scale = out.stream(1).ok_or(av::Error::StreamNotFound)?.time_base();
        for (i, chunk) in audio.chunks(8192).enumerate() {
            let mut packet = av::Packet::copy(chunk);
            packet.set_stream(1);
            packet.set_pts(Some((i * 2048) as i64));
            packet.set_dts(packet.pts());
            packet.set_duration((chunk.len() / 4) as i64);
            packet.rescale_ts(samples, scale);
            packet.write_interleaved(&mut out)?;
        }
    }
    out.write_trailer()
}

fn store_clip(path: &Path, mut frames: Frames, audio: &[u8], still: &[u8], rate: FrameRate) -> Result<bool, ()> {
    if frames.len() <= 2 && audio.is_empty() { return Ok(false); }
    if frames.is_empty() { frames.push((0, still.to_vec())); }
    let end = (frames.last().unwrap().0 + 40).max(frames[0].0 + (audio.len() / 192) as i64);
    frames.push((end, still.to_vec()));
    let path = path.with_extension("mov");
    if movie(&path, &frames, audio, rate).is_err() {
        let _ = fs::remove_file(path);
        return Err(());
    }
    Ok(true)
}

pub(super) fn capture(url: &Url, id: &str, out: &Path, previous: Option<u64>, rate: FrameRate, progress: &Progress) -> Result<Imported, &'static str> {
    // Derive the preview from the exact settled JPEG while the viewer is
    // advancing. A second screenshot at another scale can trigger a repaint
    // that the screencast would interpret as animation.
    let temp = out.join("parts");
    let run = |parallel| std::thread::scope(|scope| {
        fs::create_dir(&temp).map_err(|_| STORAGE)?;
        let (tx, rx) = std::sync::mpsc::sync_channel::<PathBuf>(MAX_STEPS);
        let worker = std::thread::Builder::new().name("Canva thumbnails".into()).spawn_scoped(scope, move || {
            #[cfg(not(windows))]
            crate::prep::lower_priority();
            for path in rx {
                if let Some(jpeg) = thumbnail(&path) {
                    let _ = fs::write(path.with_extension("thumb.jpg"), jpeg);
                }
            }
        });
        let result = capture_steps(url, id, &temp, previous, rate, tx, progress, parallel);
        if let Ok(worker) = worker { let _ = worker.join(); }
        result
    });
    let result = match run(true) {
        Err(RETRY) => {
            #[cfg(test)]
            println!("Retry in one window");
            fs::remove_dir_all(&temp).map_err(|_| STORAGE)?;
            run(false)
        }
        result => result,
    };
    let (name, steps, version) = result?;
    canva_sync::save_source(out, url, id, version, rate).map_err(|_| STORAGE)?;
    let mut slides = vec![];
    let mut review = vec![];
    for (i, step) in steps.into_iter().enumerate() {
        let from = step.path(&temp);
        let path = out.join(format!("{:03}.jpg", i + 1));
        for ext in ["jpg", "thumb.jpg", "mov"] {
            if (ext == "mov" && !step.clip) || (ext == "thumb.jpg" && !from.with_extension(ext).exists()) { continue; }
            fs::rename(from.with_extension(ext), path.with_extension(ext)).map_err(|_| STORAGE)?;
        }
        if step.review { review.push((i + 1) as u32); }
        let label = if step.build == 0 { step.page.to_string() } else { format!("{}.{}", step.page, step.build) };
        slides.push(public_slide(id, i + 1, label, &path, step.clip));
    }
    let _ = fs::remove_dir_all(&temp);
    Ok(public_deck(id, name, slides, review))
}

pub(crate) fn thumbnail(path: &Path) -> Option<Vec<u8>> {
    crate::editors::picture_poster(path, false).ok()?.frames.pop()
}

const RETRY: &str = "Canva: retry single window";

fn revision(viewer: &mut Viewer, url: &Url) -> Result<Option<u64>, &'static str> {
    let marker = canva_sync::marker(url).ok_or(LINK)?;
    // Read only the revision of the design actually open in this viewer.
    let expression = format!(r#"(() => {{
        const marker = {};
        for (const script of document.scripts) {{
            if (script.src) continue;
            const raw = script.textContent, at = raw.indexOf(marker);
            if (at >= 0) return Number.parseInt(raw.slice(at + marker.length), 10);
        }}
        return null;
    }})()"#, json!(marker));
    let source = viewer.call("Runtime.evaluate", json!({"expression":expression, "returnByValue":true}))?;
    Ok(source["result"]["value"].as_u64())
}

fn opening_clip(viewer: &mut Viewer, progress: &Progress, path: &Path) -> Result<bool, &'static str> {
    let replay = r#"(async () => {
        const dialog = document.querySelector('[role=dialog]');
        if (location.origin !== 'https://www.canva.com' || !location.pathname.endsWith('/view')
            || !dialog?.textContent.includes("Thanks for viewing!")) return false;
        const restart = [...dialog.querySelectorAll('label,button')].find(e=>e.textContent.trim()==='Restart');
        if (!restart) return false;
        restart.click();
        const end = performance.now() + 1800;
        while (performance.now() < end) {
            await new Promise(r=>requestAnimationFrame(r));
            if (!document.querySelector('[role=dialog]') &&
                document.querySelector('[role=slider][aria-valuenow="1"]')) return true;
        }
        return false;
    })()"#;
    if viewer.evaluate(replay)? != true || viewer.state()?["page"] != 1 {
        #[cfg(test)]
        println!("Opening replay unavailable");
        return Ok(false);
    }
    let (state, frames) = viewer.record(false, progress, 1)?;
    if state["page"] != 1 || viewer.review { return Ok(false); }
    let saved = fs::read(&path).map_err(|_| STORAGE)?;
    // A compositor can publish the final frame just after the
    // animation stops. Retry briefly before using the still.
    for delay in [0, 160, 320] {
        if delay > 0 {
            std::thread::sleep(Duration::from_millis(delay));
            let state = viewer.state()?;
            if state["page"] != 1 || state["ready"] != true || state["media"] == true {
                return Ok(false);
            }
        }
        if viewer.still()? == saved {
            return store_clip(path, frames, &viewer.audio, &saved, viewer.rate).map_err(|_| STORAGE);
        }
    }
    Ok(false)
}

struct Step {
    page: u64,
    build: u32,
    review: bool,
    clip: bool,
}

impl Step {
    fn path(&self, out: &Path) -> PathBuf {
        out.join(format!("part-{}-{}.jpg", self.page, self.build))
    }
}

struct Capture<'a> {
    total: u64,
    out: &'a Path,
    progress: &'a Progress,
    thumbnails: std::sync::mpsc::SyncSender<PathBuf>,
}

impl Capture<'_> {
    fn save(&self, viewer: &mut Viewer, page: u64, build: u32, still: &[u8], frames: Frames) -> Result<Step, &'static str> {
        if build > 32 { return Err(LIMIT); }
        if image::ImageReader::with_format(std::io::Cursor::new(still), image::ImageFormat::Jpeg)
            .into_dimensions().ok() != Some((WIDTH, HEIGHT)) {
            return Err(VIEWER);
        }
        let mut step = Step { page, build, review: viewer.review, clip: false };
        let path = step.path(self.out);
        fs::write(&path, still).map_err(|_| STORAGE)?;
        let _ = self.thumbnails.try_send(path.clone());
        if !step.review {
            match store_clip(&path, frames, &viewer.audio, still, viewer.rate) {
                Ok(saved) => step.clip = saved,
                Err(()) => step.review = true,
            }
        }
        self.progress.captured(build == 0)?;
        Ok(step)
    }

    // Start at the *previous* settled page. The first press captures the
    // real transition, including any remaining click builds on that page.
    fn range(&self, mut viewer: Viewer, mut page: u64, stop: u64, mut still: Vec<u8>) -> Result<Part, &'static str> {
        let start = still.clone();
        let mut build = 0;
        let mut steps = vec![];
        let mut ended = false;
        while page < stop || stop == self.total {
            let (state, movement) = viewer.record(true, self.progress, page)?;
            if page == self.total && state["ended"] == true {
                ended = true;
                break;
            }
            let next = state["page"].as_u64().ok_or(VIEWER)?;
            if state["pages"] != self.total || next < page || next > page + 1 { return Err(VIEWER); }
            let after = viewer.still()?;
            if next == page {
                if after == still {
                    if page == self.total { break; }
                    return Err(VIEWER);
                }
                build += 1;
            } else {
                page = next;
                build = 0;
            }
            steps.push(self.save(&mut viewer, page, build, &after, movement)?);
            still = after;
        }
        Ok(Part { viewer, start, last: still, steps, ended })
    }
}

struct Part {
    viewer: Viewer,
    start: Vec<u8>,
    last: Vec<u8>,
    steps: Vec<Step>,
    ended: bool,
}

// Reserve CPU for playback. Never split if we
// cannot verify a common revision or the computer has few logical CPUs.
fn lanes(total: u64, version: Option<u64>, cpus: usize) -> usize {
    if version.is_none() { return 1; }
    (cpus / 4).min(total as usize / 6).clamp(1, 4)
}

fn ready(viewer: &mut Viewer, page: u64) -> Result<Value, &'static str> {
    let start = Instant::now();
    loop {
        std::thread::sleep(Duration::from_millis(160));
        if start.elapsed().as_secs() > 25 { return Err(VIEWER); }
        let state = viewer.state()?;
        if state["page"] == page && state["ready"] == true {
            std::thread::sleep(Duration::from_millis(1200));
            let settled = viewer.state()?;
            if settled["page"] == page && settled["ready"] == true && settled["moving"] != true {
                return Ok(settled);
            }
        }
    }
}

fn capture_steps(url: &Url, id: &str, out: &Path, previous: Option<u64>, rate: FrameRate,
                 thumbnails: std::sync::mpsc::SyncSender<PathBuf>, progress: &Progress,
                 parallel: bool) -> Result<(String, Vec<Step>, Option<u64>), &'static str> {
    progress.phase(Phase::CanvaOpening);
    let mut viewer = Viewer::open(url, id, rate)?;
    // The page counter appears before the first illustration, fonts and
    // opening animation settle. Load the other ranges during that time.
    let start = Instant::now();
    let total = loop {
        std::thread::sleep(Duration::from_millis(120));
        if start.elapsed().as_secs() > 25 { return Err(VIEWER); }
        let state = viewer.state()?;
        if state["page"] == 1 && let Some(total) = state["pages"].as_u64() { break total; }
    };
    if !(1..=MAX_PAGES).contains(&total) { return Err(LIMIT); }
    progress.saved(0, total, 0);
    let version = revision(&mut viewer, url)?;
    if previous.is_some() && version == previous {
        let _ = viewer.send(3, "Browser.close", json!({}));
        return Err(canva_sync::CURRENT);
    }
    let cpus = std::thread::available_parallelism().map_or(1, usize::from);
    let count = if parallel { lanes(total, version, cpus) } else { 1 };
    let ctx = Capture { total, out, progress, thumbnails };
    let boundaries = |i: usize| 1 + (total - 1) * i as u64 / count as u64;
    let (mut part, mut steps, first) = std::thread::scope(|scope| {
        let mut others = vec![];
        let ctx = &ctx;
        for i in 1..count {
            let (start, stop) = (boundaries(i), boundaries(i + 1));
            let bytes = viewer.bytes.clone();
            let deadline = viewer.deadline;
            let mut target = url.clone();
            target.set_fragment(Some(&start.to_string()));
            let worker = std::thread::Builder::new().name(format!("Canva {start}")).spawn_scoped(scope, move || {
                let mut window = Viewer::open(&target, id, rate)?;
                window.bytes = bytes;
                window.deadline = deadline;
                let first = ready(&mut window, start)?;
                if first["pages"] != total || first["media"] == true || revision(&mut window, url)? != version {
                    return Err(VIEWER);
                }
                let still = window.still()?;
                ctx.range(window, start, stop, still)
            }).map_err(|_| RETRY)?;
            others.push(worker);
        }
        let first = ready(&mut viewer, 1)?;
        if first["pages"] != total { return Err(VIEWER); }
        let frames = if first["media"] == true {
            let (state, frames) = viewer.record(false, progress, 1)?;
            if state["page"] != 1 { return Err(VIEWER); }
            frames
        } else { vec![] };
        let still = viewer.still()?;
        let opening = ctx.save(&mut viewer, 1, 0, &still, frames)?;
        let mut part = ctx.range(viewer, 1, boundaries(1), still)?;
        let mut steps = vec![opening];
        steps.append(&mut part.steps);
        for worker in others {
            let mut next = worker.join().map_err(|_| RETRY)?.map_err(|e| if e == LIMIT || e == STORAGE { e } else { RETRY })?;
            // A different final image (video, build state, refresh) is
            // ambiguous. Discard the uncommitted run and walk normally.
            if next.start != part.last { return Err(RETRY); }
            let _ = part.viewer.send(3, "Browser.close", json!({}));
            steps.append(&mut next.steps);
            part = next;
        }
        Ok((part, steps, first))
    })?;
    progress.phase(Phase::CanvaFinishing);
    if part.ended && first["media"] != true {
        let path = steps[0].path(out);
        steps[0].clip = opening_clip(&mut part.viewer, progress, &path).unwrap_or(false);
    }
    let _ = part.viewer.send(3, "Browser.close", json!({}));
    let name = first["title"].as_str().filter(|s| !s.is_empty()).unwrap_or("Canva").to_owned();
    Ok((name, steps, version))
}


pub(super) fn public_slide(id: &str, i: usize, label: String, path: &Path, clip: bool) -> Slide {
    let size = [WIDTH as f32, HEIGHT as f32];
    let rect = [0., 0., size[0], size[1]];
    let elements = vec![Element::Image { group: String::new(),
        name: "Slide".into(),
        rect,
        path: path.to_string_lossy().into_owned(),
        opacity: 1.,
    }];
    let mut slide = Slide {
        id: format!("{id}-s{i}"),
        label,
        enabled: true,
        size,
        elements,
        source_text: Some(SourceText::default()),
        ..Default::default()
    };
    if clip {
        slide.elements.push(Element::Video {
            name: "Canva".into(), rect: [0., 0., slide.size[0], slide.size[1]],
            path: path.with_extension("mov").to_string_lossy().into_owned(), opacity: 1., looping: false,
        });
    }
    slide
}

pub(super) fn public_deck(id: &str, name: String, slides: Vec<Slide>, review: Vec<u32>) -> Imported {
    Imported {
        doc: Presentation {
            id: id.into(),
            name: name.clone(),
            library: "PPT".into(),
            groups: vec![Group {
                id: format!("{id}-g"),
                name: "Slides".into(),
                slides,
                ..Default::default()
            }],
            deck: Some(DeckImport {
                file: name,
                original_id: String::new(),
                pictures: DeckPictures::Canva,
                editable_source: false,
                review_pages: review,
                missing_fonts: vec![],
                overflow_pages: vec![],
            }),
            ..Default::default()
        },
        embedded_fonts: vec![],
    }
}

pub(super) fn prepare(url: &Url, dir: &Path, rate: FrameRate, progress: &Progress) -> Result<Imported, String> {
    let id = format!("canva-{:016x}", super::unique("canva", 0));
    let out = dir.join(&id);
    fs::create_dir_all(dir).map_err(|_| STORAGE)?;
    fs::create_dir(&out).map_err(|_| STORAGE)?;
    capture(url, &id, &out, None, rate, progress).map_err(|reason| {
        let _ = fs::remove_dir_all(&out);
        reason.to_string()
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn capture_slots_follow_the_booth_clock_without_thinning_a_slow_viewer() {
        for rate in FrameRate::ALL {
            let hz = rate.fps().round() as i64;
            // One minute at the higher rate, with millisecond timestamps.
            let source = if hz == 30 { rate.fps() * 2. } else { rate.fps() };
            let mut slots = (0..3600).map(|n| {
                capture_tick(rate, (1000. * f64::from(n) / source).round() as i64)
            }).collect::<Vec<_>>();
            slots.dedup();
            assert_eq!(slots, (0..hz * 60).collect::<Vec<_>>());
            let mut slow = (0..270).map(|n| capture_tick(rate, n * 1000 / 27)).collect::<Vec<_>>();
            slow.dedup();
            assert_eq!(slow.len(), 270);
            assert_eq!(capture_tick(rate, 0), 0);
        }
    }

    #[test]
    fn parallel_capture_requires_a_revision_and_reserves_cpu_for_live() {
        assert_eq!(lanes(37, None, 32), 1);
        assert_eq!(lanes(37, Some(42), 4), 1);
        assert_eq!(lanes(8, Some(42), 24), 1);
        assert_eq!(lanes(37, Some(42), 8), 2);
        assert_eq!(lanes(37, Some(42), 32), 4);
    }

    #[test]
    fn only_canva_public_view_urls_and_short_links() {
        assert!(parse("https://canva.link/Ab09").is_ok());
        let public = "https://www.canva.com/design/abc_1/x-A/view";
        assert_eq!(
            parse(&format!("{public}?utm_source=share#3")).unwrap().as_str(),
            public
        );
        for s in [
            "https://www.canva.com/design/a/b/edit",
            "http://canva.link/a",
            "https://canva.link@localhost/x",
            "https://other@canva.link/a",
            "https://canva.link:123/a",
            "https://www.canva.com.attacker.test/design/a/b/view",
            "https://canva.link/a%2fb",
        ] {
            assert!(parse(s).is_err());
        }
        let mut r = pb::ImportDeck {
            canva_url: public.into(),
            library: "PPT".into(),
            ..Default::default()
        };
        assert!(valid_request(&r));
        r.path = "other.pdf".into();
        assert!(!valid_request(&r));
    }

    #[test]
    #[ignore = "Requires a local Chromium browser"]
    fn canva_motion_smoke() {
        for rate in [FrameRate::Fps30, FrameRate::Fps60] { motion_smoke(rate); }
    }

    fn motion_smoke(rate: FrameRate) {
        let folder = PathBuf::from(std::env::var_os("MP_TEST_OUTPUT").unwrap()).join(rate.to_string());
        fs::create_dir_all(&folder).unwrap();
        let mut viewer = Viewer::open(&Url::parse("about:blank").unwrap(), "canva-motion-test", rate).unwrap();
        viewer
            .call(
                "Runtime.evaluate",
                json!({"expression": r#"
            document.body.style.cssText = "background:navy;transition:background 0.7s linear";
            window.onkeydown = e => { if (e.key==='ArrowRight') document.body.style.background='gold' };
        "#}),
            )
            .unwrap();
        viewer.inspect = "({ready:true, page:2})";
        std::thread::sleep(Duration::from_millis(300));
        let (_, frames) = viewer.record(true, &Progress::default(), 1).unwrap();
        assert!(frames.len() > 3);
        let path = folder.join("motion.mov");
        movie(&path, &frames, &[], rate).unwrap();
        let mut input = ffmpeg_next::format::input(&path).unwrap();
        assert!(input.duration() > 400_000);
        let times: Vec<_> = input.packets().map(|(stream, packet)|
            packet.pts().unwrap() as f64 * f64::from(stream.time_base()) * rate.fps()
        ).collect();
        assert_eq!(times.len(), frames.len());
        assert!(times.windows(2).all(|t| t[1] - t[0] >= 0.9999));
        assert!(times.iter().all(|t| (t - t.round()).abs() < 0.0001));
        let video = input.stream(0).unwrap();
        let decoder = ffmpeg_next::codec::context::Context::from_parameters(video.parameters())
            .unwrap()
            .decoder()
            .video()
            .unwrap();
        assert_eq!((decoder.width(), decoder.height()), (WIDTH, HEIGHT));
        println!(
            "Motion recorded {} frames over {} ms",
            frames.len(),
            input.duration() / 1000
        );
        // A synthetic, same-origin slide with a 1 s WAV. Verify that the
        // silent browser still records the element, and the booth can decode it.
        viewer.evaluate(r#"new Promise(resolve => {
            const bytes = new Uint8Array(44 + 16000), header = new DataView(bytes.buffer);
            const put = (at, text) => bytes.set(new TextEncoder().encode(text), at);
            put(0,'RIFF'); put(8,'WAVEfmt '); put(36,'data');
            for (const [at,n] of [[4,16036],[16,16],[24,8000],[28,16000],[40,16000]])
                header.setUint32(at,n,true);
            for (const [at,n] of [[20,1],[22,1],[32,2],[34,16]]) header.setUint16(at,n,true);
            for (let i=0;i<8000;i++) header.setInt16(44+2*i, 10000*Math.sin(i*0.34), true);
            const audio = new Audio(URL.createObjectURL(new Blob([bytes], {type:'audio/wav'})));
            document.body.appendChild(document.createElement('main')).appendChild(audio);
            audio.onplaying = () => resolve(true);
            audio.play().catch(()=>resolve(false));
        })"#).unwrap();
        viewer.inspect = "({ready:true,page:1,media:true,playing:!document.querySelector('audio').ended})";
        let (_, frames) = viewer.record(false, &Progress::default(), 1).unwrap();
        assert!(!viewer.review);
        assert!(viewer.audio.len() > 150_000 && viewer.audio.iter().any(|n| *n != 0));
        let path = folder.join("audio.mov");
        let last = viewer.still().unwrap();
        assert_eq!(store_clip(&path, frames, &viewer.audio, &last, rate), Ok(true));
        assert!(audio::Source::open(&path, rate.fps(), false).is_ok());
        let _ = viewer.send(3, "Browser.close", json!({}));
    }

    #[test]
    #[ignore = "Requires an explicitly provided public deck and a local browser"]
    fn canva_public_smoke() {
        let raw = std::env::var("MP_TEST_CANVA").unwrap();
        let dest = PathBuf::from(std::env::var_os("MP_TEST_OUTPUT").unwrap());
        let url = resolve(&raw).unwrap();
        let progress = Progress::default();
        let rate = std::env::var("MP_TEST_RATE").unwrap_or_else(|_| "60".into()).parse().unwrap();
        let copy = prepare(&url, &dest, rate, &progress).unwrap();
        let steps = &copy.doc.groups[0].slides;
        let count = page_number(steps.last().unwrap()).unwrap();
        let movies = steps.iter().filter(|s| s.elements.len() == 2).count();
        println!(
            "Canva prepared {count} pages, {} steps, {movies} clips",
            steps.len()
        );
        let last = progress.0.lock().unwrap().last.clone();
        assert_eq!((last.completed, last.total, last.canva_steps), (count, count, steps.len() as u32));
        assert_eq!(page_number(&steps[0]), Some(1));
        assert!(
            steps
                .windows(2)
                .all(|pair| page_number(&pair[1]).unwrap() - page_number(&pair[0]).unwrap() <= 1)
        );
        assert!(copy.doc.deck.as_ref().unwrap().review_pages.is_empty());
        let mut docs = api::Library::default();
        docs.apply_presentation(&pb::EditPresentation {
            id: copy.doc.id.clone(),
            ops: vec![pb::PresentationOp {
                op: Some(pb::presentation_op::Op::Replace(api::convert::presentation(&copy.doc))),
            }],
            ..Default::default()
        }).unwrap();
        let start = Instant::now();
        let mut link = canva_sync::PublicLink::new(resolve(&raw).unwrap());
        let cached = canva_sync::already_saved(&docs, &dest, &mut link, rate);
        println!("Verified existing copy: {}, lookup took {:?}", cached.is_some(), start.elapsed());
        if let Some(saved) = cached {
            assert_eq!(saved.presentation_id, copy.doc.id);
            assert_eq!(saved.canva_clips as usize, movies);
        }
        for slide in steps {
            if let Element::Image { path, .. } = &slide.elements[0] {
                assert_eq!(image::image_dimensions(path).unwrap(), (WIDTH, HEIGHT));
            }
            if let Some(Element::Video { path, .. }) = slide.elements.get(1) {
                assert_eq!(Path::new(path).extension().unwrap(), "mov");
                let video = ffmpeg_next::format::input(path).unwrap();
                assert!(video.duration() > 0);
            }
        }
    }
}
