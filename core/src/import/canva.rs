//! Prepare the public viewer off air. The browser and share link never reach
//! the renderer. Each confirmed click has a still and, if it moved, a clip with the available slide audio.
//! Canva came first, so its name stands in ids, messages and stored files. Google Slides goes the same way.
use super::*;
use base64::{Engine as _, engine::general_purpose::STANDARD};
use serde_json::{Value, json};
use std::{
    collections::{HashMap, HashSet},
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
/// Google says at once that a link is closed or gone.
const PRIVATE: &str = "Canva: private";
const HEIGHT: u32 = 1080;
const MAX_PAGES: u64 = 150;
pub(super) const MAX_STEPS: usize = 500;
/// The most steps after the first on one page.
pub(super) const MAX_BUILDS: u32 = 100;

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

#[derive(Clone, Copy, PartialEq)]
pub(crate) enum Site { Canva, Google }

impl Site {
    /// The site of a viewer address. A short link has none until `resolve`.
    pub(crate) fn of(url: &Url) -> Option<Self> {
        match url.host_str()? {
            "www.canva.com" => Some(Self::Canva),
            "docs.google.com" => Some(Self::Google),
            _ => None,
        }
    }

    fn name(self) -> &'static str {
        match self { Self::Canva => "Canva", Self::Google => "Google Slides" }
    }

    /// Says what the page shows now. The page of Canva and of Google differ, the answer does not.
    fn inspect(self) -> &'static str {
        match self {
            Self::Canva => include_str!("canva_viewer.js"),
            Self::Google => include_str!("google_viewer.js"),
        }
    }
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
    if url.host_str() == Some("docs.google.com") {
        // Every address of a deck has its id after "d": to edit, to view, to present, of a second
        // account, of a school, and published to the web. All open the same bare viewer.
        let at = segments.iter().position(|s| *s == "presentation").ok_or(LINK)?;
        let known = match &segments[..at] { [] => true, ["a", domain] => domain.len() <= 253, _ => false };
        let rest = match &segments[at + 1..] { ["u", n, rest @ ..] if component(n) => rest, rest => rest };
        let id = match rest {
            ["d", "e", id, ..] if component(id) => format!("e/{id}"),
            ["d", id, ..] if id.len() >= 20 && component(id) => id.to_string(),
            _ => return Err(LINK),
        };
        if !known { return Err(LINK); }
        let key = url.query_pairs().find(|(k, v)| k == "resourcekey" && component(v))
            .map_or(String::new(), |(_, v)| format!("&resourcekey={v}"));
        return Url::parse(&format!("https://docs.google.com/presentation/d/{id}/embed?start=false&loop=false&rm=minimal{key}"))
            .map_err(|_| LINK);
    }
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
    match Site::of(&url) {
        // Ask before a browser starts, so a closed link says so in a second.
        Some(Site::Google) => {
            let code = canva_sync::open(&url)?.status().as_u16();
            return match code { 200 => Ok(url), 301..=303 | 401 | 403 | 404 | 410 => Err(PRIVATE), _ => Err(VIEWER) };
        }
        Some(Site::Canva) => return Ok(url),
        None => (),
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
    if Site::of(&target) != Some(Site::Canva) {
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

/// Where the videos of Google Slides begin among the elements of a slide. Its picture and the
/// recording of its motion come first.
pub(crate) fn media_from(slide: &Slide) -> usize {
    if page_number(slide).is_none() { return slide.elements.len(); }
    slide.elements.iter().position(|e| matches!(e, Element::Video { name, .. } if name == MEDIA))
        .unwrap_or(slide.elements.len())
}

/// `path` is a video or sound of the deck, not the recording of one click.
pub(crate) fn plays_on(slide: &Slide, path: &str) -> bool {
    page_number(slide).is_some() && (slide.pptx_audio.iter().any(|p| p == path)
        || slide.elements[media_from(slide)..].iter().any(|e| matches!(e, Element::Video { path: p, .. } if p == path)))
}

/// The recording of the motion of this step.
pub(crate) fn clip(slide: &Slide) -> bool {
    page_number(slide).is_some() && media_from(slide) == 2
}

/// What moves or sounds in a deck: the recorded steps, and each video, sound and animated picture that plays from its own file.
pub(super) fn clips(doc: &Presentation) -> u32 {
    let slides = || doc.groups.iter().flat_map(|g| &g.slides).filter(|s| page_number(s).is_some());
    // A video that plays on over the next click stands on each of those steps.
    let own: HashSet<&str> = slides().flat_map(|s| {
        let videos = s.elements.iter().filter_map(|e| match e {
            Element::Video { name, path, .. } if name == MEDIA => Some(path.as_str()),
            _ => None,
        });
        videos.chain(s.pptx_audio.iter().map(String::as_str))
    }).collect();
    (slides().filter(|s| clip(s)).count() + own.len()) as u32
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
    loaded: Instant,
    /// How many pictures the browser sent for this click.
    pictures: u32,
    /// The time of each picture in milliseconds, while we hold the clock of the page.
    times: Option<Vec<f64>>,
}

impl Viewer {
    fn open(url: &Url, id: &str, rate: FrameRate) -> Result<Self, &'static str> {
        let profile = std::env::temp_dir().join(format!("mypresenter-{id}-{:016x}", super::unique("browser", 0)));
        fs::create_dir(&profile).map_err(|_| STORAGE)?;
        let site = Site::of(url).unwrap_or(Site::Canva);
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
                    // Videos of a deck play from their own files. Their players only cost time here.
                    .args((site == Site::Google).then_some(
                        "--host-resolver-rules=MAP *.youtube.com ~NOTFOUND, MAP *.youtube-nocookie.com ~NOTFOUND, MAP youtube.googleapis.com ~NOTFOUND"))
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
            // Google Slides moves frame by frame. A long deck takes a slow computer some minutes.
            deadline: start + Duration::from_secs(if site == Site::Google { 900 } else { 274 }),
            frames: vec![], rate,
            bytes: Arc::default(),
            audio: vec![],
            review: false,
            inspect: site.inspect(),
            loaded: Instant::now(),
            pictures: 0,
            times: None,
        };
        viewer.call("Browser.setDownloadBehavior", json!({"behavior":"deny"}))?;
        viewer.call(
            "Emulation.setDeviceMetricsOverride",
            json!({"width":WIDTH,"height":HEIGHT,"deviceScaleFactor":1,"mobile":false}),
        )?;
        if site == Site::Google {
            viewer.call("Page.enable", json!({}))?;
            viewer.call("Page.addScriptToEvaluateOnNewDocument", json!({"source":include_str!("google_clock.js")}))?;
        }
        // Opening the viewer includes the first remote HTTP response.
        // Keep the shorter deadline for all subsequent local CDP commands.
        viewer.ws.get_mut().set_read_timeout(Some(Duration::from_secs(30))).map_err(|_| BROWSER)?;
        viewer.call("Page.navigate", json!({"url":url.as_str()}))?;
        viewer.ws.get_mut().set_read_timeout(Some(Duration::from_secs(8))).map_err(|_| BROWSER)?;
        viewer.loaded = Instant::now();
        Ok(viewer)
    }

    fn account(&self, n: usize) -> Result<(), &'static str> {
        if self.bytes.fetch_add(n, std::sync::atomic::Ordering::Relaxed) + n > 3 * 1024 * 1024 * 1024 {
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
            if let Some(reply) = self.receive(msg)? { return Ok(reply); }
        }
    }

    /// Wait until the browser sent this many pictures of the click.
    fn pictures(&mut self, count: u32) -> Result<(), &'static str> {
        if self.pictures >= count { return Ok(()); }
        let start = Instant::now();
        self.ws.get_mut().set_read_timeout(Some(Duration::from_millis(20))).map_err(|_| BROWSER)?;
        while self.pictures < count && start.elapsed() < Duration::from_millis(500) {
            match self.ws.read() {
                Ok(msg) => { self.receive(msg)?; }
                Err(tungstenite::Error::Io(e)) if matches!(e.kind(), std::io::ErrorKind::WouldBlock | std::io::ErrorKind::TimedOut) => (),
                Err(_) => return Err(BROWSER),
            }
        }
        self.ws.get_mut().set_read_timeout(Some(Duration::from_secs(8))).map_err(|_| BROWSER)
    }

    /// Keep a picture of the page. Any other message is the answer to a call, or nothing we need.
    fn receive(&mut self, msg: Message) -> Result<Option<Value>, &'static str> {
        let Message::Text(text) = msg else { return Ok(None) };
        let mut reply: Value = serde_json::from_str(&text).map_err(|_| BROWSER)?;
        if reply["id"] == 1 {
            if reply.get("error").is_some() {
                return Err(BROWSER);
            }
            return Ok(Some(reply["result"].take()));
        }
        if reply["method"] == "Page.screencastFrame" {
            let p = &reply["params"];
            self.send(2, "Page.screencastFrameAck", json!({"sessionId":p["sessionId"]}))?;
            self.pictures += 1;
            let ms = match &self.times {
                Some(times) => times.get(self.pictures as usize - 1).or(times.last()).map_or(0, |t| t.round() as i64),
                None => (p["metadata"]["timestamp"].as_f64().ok_or(VIEWER)? * 1000.).round() as i64,
            };
            // Acknowledge every update, but reject oversampling before
            // base64 decoding or counting the bytes against the deck.
            // Google Slides moves one output frame at a time and needs no such check.
            if self.times.is_none() && let (Some((first, _)), Some((last, _))) = (self.frames.first(), self.frames.last())
                && capture_tick(self.rate, ms.saturating_sub(*first))
                    <= capture_tick(self.rate, last.saturating_sub(*first))
            {
                return Ok(None);
            }
            let data = STANDARD
                .decode(p["data"].as_str().ok_or(VIEWER)?)
                .map_err(|_| VIEWER)?;
            if self.frames.last().is_some_and(|(_, prev)| prev == &data) {
                return Ok(None);
            }
            self.account(data.len())?;
            if self.frames.len() >= 1440 {
                return Err(LIMIT);
            }
            self.frames.push((ms, data));
        }
        Ok(None)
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

    /// Stop the clock of Google Slides. From here the page moves only in `play`.
    fn hold(&mut self) -> Result<(), &'static str> {
        self.evaluate("__mpClock.hold()")?;
        self.times = Some(vec![]);
        self.call("Page.startScreencast", json!({"format":"jpeg","quality":91,"maxWidth":WIDTH,"maxHeight":HEIGHT}))?;
        Ok(())
    }

    /// One click in Google Slides, frame by frame at the rate of the booth. `length` is the time its
    /// effects take. A slow computer only takes longer, it loses no frame.
    fn play(&mut self, length: f64, progress: &Progress) -> Result<(Value, Frames), &'static str> {
        self.frames.clear();
        self.audio.clear();
        self.review = false;
        self.pictures = 0;
        let frame = 1000. / self.rate.fps();
        self.times = Some(vec![]);
        let start = Instant::now();
        let mut heartbeat = start;
        let mut count = 0_u32;
        let state = loop {
            if let Some(times) = &mut self.times { times.push(f64::from(count) * frame); }
            let state = self.evaluate(&format!("__mpClock.step({frame}, {}).then(() => ({}))", count == 0, self.inspect.trim()))?;
            count += 1;
            // Each frame gives one picture. The browser drops pictures when more than two are on their way.
            self.pictures(count.saturating_sub(2))?;
            if heartbeat.elapsed() >= Duration::from_secs(2) {
                progress.update(|_| {});
                heartbeat = Instant::now();
            }
            if state["ready"] == true && f64::from(count) * frame > length && state["quiet"].as_f64().is_some_and(|quiet| quiet > 1.5 * frame) {
                break state;
            }
            if start.elapsed().as_secs() >= 60 || count > 1440 { return Err(VIEWER); }
        };
        self.pictures(count)?;
        let mut frames = std::mem::take(&mut self.frames);
        // A click without an effect shows its result at once.
        if length == 0. { frames.clear(); }
        #[cfg(test)]
        println!("Click: {count} frames of {length} ms in {} ms, {} of {} pictures", start.elapsed().as_millis(), frames.len(), self.pictures);
        Ok((state, frames))
    }

    /// One round of the animated pictures on a page at rest, and its length. None when nothing repeats.
    fn round(&mut self, progress: &Progress) -> Result<Option<(Frames, i64)>, &'static str> {
        let frame = 1000. / self.rate.fps();
        let plan = self.evaluate(&format!("__mpClock.round({frame})"))?;
        let Some(length) = plan["length"].as_f64() else { return Ok(None) };
        let times = plan["times"].as_array().ok_or(VIEWER)?.iter().map(|t| t.as_f64().ok_or(VIEWER)).collect::<Result<Vec<_>, _>>()?;
        self.frames.clear();
        self.pictures = 0;
        self.times = Some(vec![]);
        let mut before = 0.;
        // The last step comes back to the picture at the start. It is not part of the round.
        for (count, time) in std::iter::once(0.).chain(times).chain([length]).enumerate() {
            if time < length && let Some(times) = &mut self.times { times.push(time); }
            if time == length { self.pictures(count as u32)?; }
            let frames = self.frames.len();
            self.evaluate(&format!("__mpClock.step({}, false)", time - before))?;
            self.pictures((count as u32).saturating_sub(1))?;
            if time == length { self.pictures(count as u32 + 1)?; self.frames.truncate(frames); }
            if count % 40 == 39 { progress.update(|_| {}); }
            before = time;
        }
        Ok(Some((std::mem::take(&mut self.frames), length.round() as i64)))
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
pub(super) fn movie(path: &Path, frames: &Frames, end: i64, audio: &[u8], rate: FrameRate) -> Result<(), ffmpeg_next::Error> {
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
        let end = frames.get(i + 1).map_or(end, |next| next.0);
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
    if movie(&path, &frames, end + 50, audio, rate).is_err() {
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
            crate::system::awaited_thread();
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
            eprintln!("Canva: the capture starts again in one window");
            fs::remove_dir_all(&temp).map_err(|_| STORAGE)?;
            run(false)
        }
        result => result,
    };
    let Captured { name, steps, version, pages, files } = result?;
    canva_sync::save_source(out, url, id, version, rate).map_err(|_| STORAGE)?;
    let mut slides: Vec<Slide> = vec![];
    let mut review = vec![];
    // The videos and sounds that began on this page. They play on over its next clicks.
    let mut playing: Vec<(&google::Media, String)> = vec![];
    let folder = out.join("media");
    let mut steps = steps.into_iter().peekable();
    let mut build = 0;
    while let Some(step) = steps.next() {
        if step.build == 0 {
            build = 0;
            playing.retain(|(media, _)| media.stays);
        }
        let page = pages.get(step.page as usize - 1);
        let media = |at: Option<usize>| page.iter().flat_map(|p| p.media.iter().zip(0..)).filter(|(m, _)| m.at == at)
            .filter_map(|(m, i)| Some((m, files.get(&(step.page, i))?.to_string_lossy().into_owned()))).collect::<Vec<_>>();
        // A video that waits for a click on the video itself gets a click of its own at the end of the page.
        let last = steps.peek().is_none_or(|next| next.page != step.page);
        let extra = if last { media(None) } else { vec![] };
        let starts = std::iter::once(media(Some(step.press))).chain(extra.into_iter().map(|m| vec![m]));
        let round = step.round.then(|| folder.join(format!("loop-{}-{}.mov", step.page, step.build)));
        if let Some(round) = &round {
            fs::create_dir_all(&folder).and_then(|()| fs::copy(step.path(&temp).with_extension("round.mov"), round)).map_err(|_| STORAGE)?;
        }
        for (n, new) in starts.enumerate() {
            let number = slides.len() + 1;
            if number > MAX_STEPS { return Err(LIMIT); }
            let (from, path) = (step.path(&temp), out.join(format!("{number:03}.jpg")));
            let clip = step.clip && n == 0;
            for ext in ["jpg", "thumb.jpg", "mov"] {
                if (ext == "mov" && !clip) || (ext == "thumb.jpg" && !from.with_extension(ext).exists()) { continue; }
                fs::copy(from.with_extension(ext), path.with_extension(ext)).map_err(|_| STORAGE)?;
            }
            let label = if build == 0 { step.page.to_string() } else { format!("{}.{build}", step.page) };
            build += 1;
            playing.extend(new);
            let mut slide = public_slide(id, number, label, &path, clip);
            // The page with its animated pictures lies under the videos.
            if let Some(round) = &round {
                add_media(&mut slide, Play { place: Some([0., 0., WIDTH as f32, HEIGHT as f32]), volume: 100, looping: true }, round.to_string_lossy().into_owned());
            }
            for (media, file) in &playing { add_media(&mut slide, media.play(), file.clone()); }
            slides.push(slide);
            if n == 0 && step.review { review.push(number as u32); }
        }
    }
    let _ = fs::remove_dir_all(&temp);
    // A video with a click of its own adds a step.
    if !pages.is_empty() { progress.saved(pages.len() as u64, pages.len() as u64, slides.len()); }
    Ok(public_deck(id, name, slides, review, !pages.is_empty()))
}

pub(crate) fn thumbnail(path: &Path) -> Option<Vec<u8>> {
    crate::editors::picture_poster(path, false).ok()?.frames.pop()
}

const RETRY: &str = "Canva: retry single window";

fn revision(viewer: &mut Viewer, url: &Url) -> Result<Option<u64>, &'static str> {
    if Site::of(url) == Some(Site::Google) {
        let source = viewer.evaluate("Math.trunc(window.viewerData?.revision) || null")?;
        return Ok(source.as_u64());
    }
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
    /// The click on this page that made it, 0 when the page arrived.
    press: usize,
    review: bool,
    clip: bool,
    /// Its animated pictures go on after the motion, in a round of their own.
    round: bool,
}

impl Step {
    fn path(&self, out: &Path) -> PathBuf {
        out.join(format!("part-{}-{}.jpg", self.page, self.build))
    }
}

/// The name of a video that plays from its own file, not from a recording.
pub(crate) const MEDIA: &str = "Google Slides";

struct Captured {
    name: String,
    steps: Vec<Step>,
    version: Option<u64>,
    /// Google Slides: the plan of each page, and the file of each video and sound that arrived.
    pages: Vec<google::Page>,
    files: HashMap<(u64, usize), PathBuf>,
}

struct Capture<'a> {
    pages: &'a [google::Page],
    total: u64,
    out: &'a Path,
    progress: &'a Progress,
    thumbnails: std::sync::mpsc::SyncSender<PathBuf>,
}

impl Capture<'_> {
    fn save(&self, viewer: &mut Viewer, page: u64, (build, press): (u32, usize), still: &[u8], frames: Frames) -> Result<Step, &'static str> {
        if build > MAX_BUILDS { return Err(LIMIT); }
        if image::ImageReader::with_format(std::io::Cursor::new(still), image::ImageFormat::Jpeg)
            .into_dimensions().ok() != Some((WIDTH, HEIGHT)) {
            return Err(VIEWER);
        }
        let seen = viewer.state()?["review"] == true;
        let mut step = Step { page, build, press, review: viewer.review || seen, clip: false, round: false };
        let path = step.path(self.out);
        fs::write(&path, still).map_err(|_| STORAGE)?;
        let _ = self.thumbnails.try_send(path.clone());
        if !viewer.review {
            match store_clip(&path, frames, &viewer.audio, still, viewer.rate) {
                Ok(saved) => step.clip = saved,
                Err(()) => step.review = true,
            }
        }
        if viewer.times.is_some() && let Some((frames, length)) = viewer.round(self.progress)? {
            step.round = movie(&path.with_extension("round.mov"), &frames, length, &[], viewer.rate).is_ok();
            step.review |= !step.round;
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
        // Google Slides names its clicks. A click that starts a video changes nothing in the picture.
        let mut press = 0;
        while page < stop || stop == self.total {
            let plan = self.pages.get(page as usize - 1);
            let clicks = plan.map_or(0, |p| p.presses.len() - 1);
            if plan.is_some() && page == self.total && press >= clicks { break; }
            let (state, movement) = if let Some(plan) = plan {
                press += 1;
                if press > clicks + 40 { return Err(VIEWER); }
                let next = self.pages.get(page as usize).map_or(0., |p| p.presses[0]);
                viewer.play(plan.presses.get(press).copied().unwrap_or(next), self.progress)?
            } else { viewer.record(true, self.progress, page)? };
            if page == self.total && state["ended"] == true {
                ended = true;
                break;
            }
            let next = state["page"].as_u64().ok_or(VIEWER)?;
            if state["pages"] != self.total || next < page || next > page + 1 { return Err(VIEWER); }
            let after = viewer.still()?;
            if next == page {
                if after == still {
                    if let Some(plan) = plan {
                        if !plan.media.iter().any(|m| m.at == Some(press)) { continue; }
                        build += 1;
                        steps.push(self.save(&mut viewer, page, (build, press), &after, vec![])?);
                        continue;
                    }
                    if page == self.total { break; }
                    return Err(VIEWER);
                }
                build += 1;
            } else {
                page = next;
                build = 0;
                press = 0;
            }
            steps.push(self.save(&mut viewer, page, (build, press), &after, movement)?);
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

/// Where the other windows begin: a page and its address. Canva opens each page by its number.
fn cuts(pages: &[google::Page], total: u64, count: usize) -> Vec<(u64, String)> {
    if !pages.is_empty() { return google::cuts(pages, count); }
    (0..count as u64).map(|i| 1 + (total - 1) * i / count as u64).map(|n| (n, n.to_string())).collect()
}

/// What the page shows, once it answers. Google sometimes sends a page that asks to load it again.
fn answer(viewer: &mut Viewer, start: Instant) -> Result<Value, &'static str> {
    let google = viewer.inspect == Site::Google.inspect();
    loop {
        if start.elapsed().as_secs() > if google { 45 } else { 25 } { return Err(VIEWER); }
        let state = viewer.state()?;
        if !state.is_null() || !google { return Ok(state); }
        if viewer.loaded.elapsed().as_secs() >= 5 && viewer.evaluate("document.readyState === 'complete'")? == true {
            viewer.call("Page.reload", json!({}))?;
            viewer.loaded = Instant::now();
        }
        std::thread::sleep(Duration::from_millis(160));
    }
}

fn ready(viewer: &mut Viewer, page: u64) -> Result<Value, &'static str> {
    let start = Instant::now();
    loop {
        std::thread::sleep(Duration::from_millis(160));
        let state = answer(viewer, start)?;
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
                 parallel: bool) -> Result<Captured, &'static str> {
    progress.phase(Phase::CanvaOpening);
    let mut viewer = Viewer::open(url, id, rate)?;
    // The page counter appears before the first illustration, fonts and
    // opening animation settle. Load the other ranges during that time.
    let start = Instant::now();
    let total = loop {
        std::thread::sleep(Duration::from_millis(120));
        let state = answer(&mut viewer, start)?;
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
    let site = Site::of(url).ok_or(LINK)?;
    let pages: Vec<google::Page> = match site {
        Site::Canva => vec![],
        Site::Google => serde_json::from_value(viewer.evaluate(include_str!("google_deck.js"))?).map_err(|_| VIEWER)?,
    };
    if site == Site::Google && pages.len() as u64 != total { return Err(VIEWER); }
    let count = match site {
        _ if !parallel => 1,
        Site::Canva => lanes(total, version, cpus),
        // Each window should save more time than it takes to open.
        Site::Google => (pages.iter().map(google::Page::work).sum::<f64>() / 5_000.) as usize,
    }.min(cpus / 4).clamp(1, if cpus >= 32 { 8 } else { 4 });
    let files = Mutex::new(HashMap::new());
    let ctx = Capture { pages: &pages, total, out, progress, thumbnails };
    let cuts = cuts(&pages, total, count);
    let stop = |i: usize| cuts.get(i + 1).map_or(total, |c| c.0);
    let (mut part, mut steps, first) = std::thread::scope(|scope| {
        let mut others = vec![];
        let ctx = &ctx;
        // Videos and sounds arrive while the pages are recorded, three at a time.
        let media: Vec<_> = pages.iter().zip(1_u64..).flat_map(|(p, n)| p.media.iter().enumerate().map(move |(i, m)| (n, i, m))).collect();
        let folder = out.with_file_name("media");
        let (files, media) = (&files, Arc::new(Mutex::new(media.into_iter())));
        let fetchers: Vec<_> = (0..3).map(|_| {
            let (media, folder) = (media.clone(), folder.clone());
            scope.spawn(move || crate::system::awaited_work(|| loop {
                let Some((page, i, one)) = media.lock().ok().and_then(|mut m| m.next()) else { return };
                if let Ok(file) = google::fetch(one, &folder, &format!("{page}-{}", i + 1)) && let Ok(mut files) = files.lock() {
                    files.insert((page, i), file);
                }
            }))
        }).collect();
        for (i, (start, address)) in cuts.iter().enumerate().skip(1) {
            let (start, stop) = (*start, stop(i));
            let bytes = viewer.bytes.clone();
            let deadline = viewer.deadline;
            let mut target = url.clone();
            target.set_fragment(Some(address));
            let worker = std::thread::Builder::new().name(format!("Canva {start}")).spawn_scoped(scope, move || {
                let mut window = Viewer::open(&target, id, rate)?;
                window.bytes = bytes;
                window.deadline = deadline;
                let first = ready(&mut window, start)?;
                if first["pages"] != total || first["media"] == true || revision(&mut window, url)? != version {
                    return Err(VIEWER);
                }
                if site == Site::Google { window.hold()?; }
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
        if site == Site::Google { viewer.hold()?; }
        let still = viewer.still()?;
        let opening = ctx.save(&mut viewer, 1, (0, 0), &still, frames)?;
        let mut part = ctx.range(viewer, 1, stop(0), still)?;
        let mut steps = vec![opening];
        steps.append(&mut part.steps);
        for worker in others {
            let mut next = worker.join().map_err(|_| RETRY)?.map_err(|e| if e == LIMIT || e == STORAGE { e } else { RETRY })?;
            // A different final image (video, build state, refresh) is
            // ambiguous. Discard the uncommitted run and walk normally.
            // Google Slides names its revision and its clicks, so only a moving picture can differ there.
            if site == Site::Canva && next.start != part.last { return Err(RETRY); }
            let _ = part.viewer.send(3, "Browser.close", json!({}));
            steps.append(&mut next.steps);
            part = next;
        }
        if site == Site::Google && fetchers.iter().any(|f| !f.is_finished()) {
            let _ = part.viewer.send(3, "Browser.close", json!({}));
            progress.phase(Phase::CanvaMedia);
        }
        fetchers.into_iter().for_each(|f| { let _ = f.join(); });
        Ok((part, steps, first))
    })?;
    progress.phase(Phase::CanvaFinishing);
    if site == Site::Canva && part.ended && first["media"] != true {
        let path = steps[0].path(out);
        steps[0].clip = opening_clip(&mut part.viewer, progress, &path).unwrap_or(false);
    }
    let _ = part.viewer.send(3, "Browser.close", json!({}));
    let name = first["title"].as_str().filter(|s| !s.is_empty()).unwrap_or(site.name()).to_owned();
    // A video that did not arrive leaves its picture. The page asks for a look.
    let files = files.into_inner().map_err(|_| STORAGE)?;
    for step in &mut steps {
        let Some(page) = pages.get(step.page as usize - 1) else { continue };
        if step.build == 0 && (0..page.media.len()).any(|i| !files.contains_key(&(step.page, i))) { step.review = true; }
    }
    Ok(Captured { name, steps, version, pages, files })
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

/// How a video or a sound plays from its own file.
#[derive(serde::Deserialize, serde::Serialize, Clone, Copy, PartialEq)]
pub(super) struct Play {
    /// Left, top, width and height on the slide. A sound has no place.
    pub(super) place: Option<[f32; 4]>,
    pub(super) volume: u32,
    pub(super) looping: bool,
}

pub(super) fn add_media(slide: &mut Slide, play: Play, path: String) {
    let Play { place, volume, looping } = play;
    match place {
        Some(rect) => slide.elements.push(Element::Video { name: MEDIA.into(), rect, path, opacity: 1., looping }),
        None => {
            slide.pptx_audio.push(path);
            slide.pptx_audio_play.push(engine::model::AudioPlay { volume_percent: volume.min(100), looping });
        }
    }
}

pub(super) fn public_deck(id: &str, name: String, slides: Vec<Slide>, review: Vec<u32>, google_slides: bool) -> Imported {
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
                google_slides,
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
        let id = "1VBTokMbexfaq9PEY1iF_Ctq0Gzv8iibWqfj7xEaNiug";
        let viewer = format!("https://docs.google.com/presentation/d/{id}/embed?start=false&loop=false&rm=minimal");
        for s in [
            format!("https://docs.google.com/presentation/d/{id}/edit?usp=sharing#slide=id.p"),
            format!("https://docs.google.com/presentation/d/{id}"),
            format!("https://docs.google.com/presentation/u/1/d/{id}/view"),
            format!("https://docs.google.com/a/school.example/presentation/d/{id}/present"),
            viewer.clone(),
        ] {
            assert_eq!(parse(&s).unwrap().as_str(), viewer, "{s}");
        }
        assert!(parse("https://docs.google.com/presentation/d/e/2PACX-1vQ/pub?start=true").unwrap().as_str().contains("/d/e/2PACX-1vQ/embed?"));
        assert!(parse(&format!("https://docs.google.com/presentation/d/{id}/edit?resourcekey=0-a_B")).unwrap().as_str().ends_with("&resourcekey=0-a_B"));
        for s in [
            format!("https://docs.google.com/document/d/{id}/edit"),
            format!("https://docs.google.com.attacker.test/presentation/d/{id}/edit"),
            format!("https://docs.google.com/x/presentation/d/{id}/edit"),
            "https://docs.google.com/presentation/create".into(),
            "https://docs.google.com/presentation/d/a%2fb/edit".into(),
        ] {
            assert!(parse(&s).is_err(), "{s}");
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
        movie(&path, &frames, frames.last().unwrap().0 + 50, &[], rate).unwrap();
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
        let begun = Instant::now();
        let copy = prepare(&url, &dest, rate, &progress).unwrap();
        let steps = &copy.doc.groups[0].slides;
        let count = page_number(steps.last().unwrap()).unwrap();
        let movies = clips(&copy.doc) as usize;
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
        println!("To review: {:?}, after {:?}", copy.doc.deck.as_ref().unwrap().review_pages, begun.elapsed());
        assert!(Site::of(&url) == Some(Site::Google) || copy.doc.deck.as_ref().unwrap().review_pages.is_empty());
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
            for path in slide.elements[1..].iter().filter_map(|e| if let Element::Video { path, .. } = e { Some(path) } else { None })
                .chain(&slide.pptx_audio) {
                let video = ffmpeg_next::format::input(path).unwrap();
                assert!(video.duration() > 0);
                println!("Step {} plays {} for {:.1} s", slide.label, Path::new(path).file_name().unwrap().display(), video.duration() as f64 / 1e6);
            }
        }
    }
}
