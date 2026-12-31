//! The booth's access profile and outbound Web gateway. The frame loop never handles its traffic.

use api::pb;
use futures_util::{Sink, SinkExt, StreamExt};
use prost::Message as _;
use serde::{Deserialize, Serialize};
use std::{io::Write, net::SocketAddr, path::{Path, PathBuf}, sync::{Arc, Mutex, RwLock, atomic::{AtomicBool, Ordering}}, time::Duration};
use tokio::{sync::watch, task::JoinSet};
use tokio_tungstenite::{connect_async, connect_async_with_config, tungstenite::{Message, client::IntoClientRequest}};
use url::Url;

mod plan_file;
mod plan_sync;
mod plan_edit;
mod plan_originals;
mod plan_preview;
mod web_policy;
pub(crate) mod turbojpeg;
mod web_preview;
mod phone_images;

#[derive(Clone, Serialize, Deserialize)]
struct Profile {
    enabled: bool,
    name: String,
    access_id: String,
    passcode: String,
    token: String,
    #[serde(default = "default_browser_control")]
    browser_control: bool,
    #[serde(default, skip_serializing_if = "std::collections::BTreeSet::is_empty")]
    shared_decks: std::collections::BTreeSet<String>,
    #[serde(skip)]
    control_epoch: u64,
    #[serde(skip)]
    frame_rate: crate::rate::FrameRate,
}

fn default_browser_control() -> bool { true }

pub(crate) fn new_passcode() -> String {
    const RANGE: u32 = 10_000;
    loop {
        let mut bytes = [0; 4];
        getrandom::fill(&mut bytes).expect("the OS random source");
        let n = u32::from_ne_bytes(bytes);
        if n < u32::MAX - u32::MAX % RANGE {
            return format!("{:04}", n % RANGE);
        }
    }
}

impl Profile {
    fn pairing_code(&self) -> String {
        if self.passcode.len() == 4 { return self.passcode.clone(); }
        // Older installations keep their original credential and Web grants.
        // Derive a separate stable PIN without truncating the old passcode.
        use sha2::{Digest, Sha256};
        let digest = Sha256::new().chain_update(b"myPresenter/pairing/v1\0")
            .chain_update(self.token.as_bytes()).finalize();
        let number = u64::from_be_bytes(digest[..8].try_into().unwrap());
        format!("{:04}", number % 10_000)
    }
}

fn save(path: &Path, profile: &Profile) -> std::io::Result<()> {
    if let Some(dir) = path.parent().filter(|dir| !dir.as_os_str().is_empty()) {
        std::fs::create_dir_all(dir)?;
    }
    let tmp = path.with_extension("tmp");
    let mut options = std::fs::OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }
    // A previous unclean exit can leave a staged file. Its contents were never committed.
    match std::fs::remove_file(&tmp) {
        Ok(()) => {}
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
        Err(e) => return Err(e),
    }
    let mut file = options.open(&tmp)?;
    file.write_all(&serde_json::to_vec_pretty(profile)?)?;
    file.sync_all()?;
    drop(file);
    std::fs::rename(tmp, path)
}

#[derive(Default)]
struct GatewayStatus {
    sync: plan_sync::Status,
    connected: bool,
    /// A signed-in PIC paired this booth with myPlan.
    paired: bool,
    access_id: Option<String>,
    /// The address of myPlan, when the gateway serves it.
    plan: Option<Url>,
    devices: Vec<pb::BoothDevice>,
    sources: std::collections::BTreeMap<String, String>,
    addresses: std::collections::BTreeMap<String, String>,
    speakers: std::collections::BTreeMap<(String, String), String>,
    phones: Option<(String, tokio::sync::mpsc::Sender<api::PhoneRelay>)>,
    entries: Vec<pb::BoothAccessEntry>,
}

impl GatewayStatus {
    /// Only myPlan uses a booth's files, so they wait on this computer until a PIC paired it.
    fn serves(&self, service: &str) -> bool {
        self.connected && (self.paired || service != "plan-files")
    }
}

type ShutdownAck = std::sync::mpsc::Sender<()>;

pub struct Access {
    path: PathBuf,
    previews: std::sync::OnceLock<(PathBuf, crate::draft_output::PreviewWorker)>,
    profile: watch::Sender<Profile>,
    endpoint: watch::Sender<Option<SocketAddr>>,
    live_rundown: watch::Sender<Option<String>>,
    shutdown: std::sync::OnceLock<tokio::sync::mpsc::Sender<ShutdownAck>>,
    service: watch::Sender<Option<(u32, u64, serde_json::Value)>>,
    speaker_video: watch::Sender<Option<serde_json::Value>>,
    gateway: Arc<RwLock<GatewayStatus>>,
    save_lock: Mutex<()>,
    plan_index: std::sync::Once,
    edits: Arc<plan_edit::Queue>,
    originals: watch::Sender<api::Library>,
    browser_operating: Arc<AtomicBool>,
}

impl Access {
    pub fn load(path: PathBuf) -> std::io::Result<Arc<Self>> {
        let profile = match std::fs::read(&path) {
            Ok(bytes) => serde_json::from_slice(&bytes)?,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
                let name = std::env::var("COMPUTERNAME").or_else(|_| std::env::var("HOSTNAME"))
                    .ok().filter(|x| !x.trim().is_empty()).unwrap_or_else(|| "myPresenter".into());
                let profile = Profile {
                    enabled: true, name: name.chars().take(80).collect(), access_id: api::new_token().replace('-', ""),
                    passcode: new_passcode(),
                    token: format!("{}{}{}", api::new_token(), api::new_token(), api::new_token()).replace('-', ""),
                    browser_control: true, shared_decks: Default::default(),
                    control_epoch: 0, frame_rate: Default::default(),
                };
                save(&path, &profile)?;
                profile
            }
            Err(e) => return Err(e),
        };
        Ok(Arc::new(Self {
            live_rundown: watch::channel(None).0,
            shutdown: Default::default(),
            originals: watch::channel(api::Library::default()).0,
            service: watch::channel(None).0,
            speaker_video: watch::channel(None).0,
            path, previews: Default::default(), profile: watch::channel(profile).0, endpoint: watch::channel(None).0,
            gateway: Arc::default(), save_lock: Mutex::new(()), plan_index: std::sync::Once::new(), edits: Default::default(),
            browser_operating: Arc::default(),
        }))
    }

    fn attachments(&self) -> PathBuf {
        self.path.with_file_name("myPlan-attachments")
    }

    pub fn list_plan_attachments(&self, card: &pb::PlanAttachmentCard, items: Vec<String>) -> std::io::Result<pb::PlanAttachmentList> {
        let folder = self.attachments();
        self.plan_index.call_once(|| plan_file::index_previous(&folder));
        plan_file::list_saved(&folder, card, items)
    }

    pub fn plan_attachment_to_import(&self, request: &pb::ImportPlanAttachment)
        -> std::io::Result<(pb::PlanAttachment, PathBuf)>
    {
        let folder = self.attachments();
        self.plan_index.call_once(|| plan_file::index_previous(&folder));
        plan_file::to_import(&folder, request)
    }

    /// Publish the applied clock, including a one-run --rate override.
    /// No disk access on the output thread when the operator changes it.
    pub fn set_frame_rate(&self, rate: crate::rate::FrameRate) {
        self.profile.send_modify(|p| p.frame_rate = rate);
    }

    fn replace_profile(&self, mut saved: Profile) {
        self.profile.send_modify(|current| {
            // A settings save can overlap a change on the frame thread.
            saved.frame_rate = current.frame_rate;
            *current = saved;
        });
    }

    pub fn set_endpoint(&self, mut addr: SocketAddr) {
        if addr.ip().is_unspecified() {
            addr.set_ip(if addr.is_ipv4() { std::net::Ipv4Addr::LOCALHOST.into() } else { std::net::Ipv6Addr::LOCALHOST.into() });
        }
        self.endpoint.send_replace(Some(addr));
    }

    // The gateway only receives a fingerprint. The public link stays with the deck.
    pub(crate) fn canva_endpoint(&self) -> Option<(Url, String)> {
        self.agent_endpoint("plan-canva")
    }

    pub(crate) fn agent_endpoint(&self, service: &str) -> Option<(Url, String)> {
        let profile = self.profile.borrow();
        if !profile.enabled || !self.gateway.read().ok()?.serves(service) { return None; }
        let mut url = self.gateway_config()?.0;
        url.set_scheme(if url.scheme() == "wss" { "https" } else { "http" }).ok()?;
        url.path_segments_mut().ok()?.clear().extend(["agent", service, &profile.access_id]);
        Some((url, profile.token.clone()))
    }

    pub(crate) fn register_canva(&self, id: &str, url: &Url) {
        use sha2::{Digest, Sha256};
        let source = format!("{:x}", Sha256::digest(url.as_str()));
        self.gateway.write().expect("gateway status").sources.insert(id.to_owned(), source);
    }

    pub fn set_live_rundown(&self, id: Option<&str>) {
        // None in the channel means the first telemetry sample has not arrived.
        let id = id.unwrap_or_default();
        self.live_rundown.send_if_modified(|value| {
            if value.as_deref() == Some(id) { return false; }
            *value = Some(id.to_owned());
            true
        });
    }

    // Take the booth clock and visit together. Keep the per-frame path free
    // of JSON encoding, allocations and network waits between whole seconds.
    pub fn service_clock(&self, t: &pb::Telemetry) {
        let Some((s, progress, preview, now)) = t.segment.as_ref().zip(t.progress.as_ref())
            .zip(t.cue_preview.as_ref()).zip(t.booth_second)
            .map(|(((s, r), p), n)| (s, r, p, n))
            .filter(|(s, r, _, _)| !s.item_id.is_empty() && s.item_id == r.item_id
                && t.rundown.as_ref() == Some(&s.rundown_id)) else {
                self.service.send_if_modified(|last| last.take().is_some());
                return;
            };
        if self.service.borrow().as_ref().is_some_and(|(n, position, _)| *n == now && *position == preview.position) {
            return;
        }
        let mut sample = serde_json::json!({
            "event":"service", "document":s.rundown_id, "revision":preview.revision.to_string(),
            "segment":s.segment_id, "item":s.item_id, "run":progress.run, "second":now,
            "elapsed":(t.time - s.item_started).max(0.) as u32, "estimate":s.estimated_seconds,
            "next":preview.item_id, "skipped":progress.skipped,
            "stage":t.stage_timer.as_ref().map(|v| v.remaining.ceil() as i32),
            "running":t.stage_timer.as_ref().is_some_and(|v| v.running)
        });
        if let Some((start, end)) = t.video_start.zip(t.video_end)
            && !t.media_failed && start <= t.time && t.time < end
        {
            sample["videoRemaining"] = ((end - t.time).ceil() as u32).into();
        }
        // Control frames are capped at 4 KiB. Never predict from a partial list.
        if sample.to_string().len() > 3900 { sample["skipped"] = serde_json::Value::Null; }
        if !progress.done.is_empty() && sample["skipped"].is_array() {
            // Omitted means no previous turns. Null keeps the clock usable
            // without inviting a speaker who may already have finished.
            if progress.done.iter().map(String::len).sum::<usize>() < 3900 {
                sample["done"] = serde_json::json!(progress.done);
            }
            if sample.get("done").is_none() || sample.to_string().len() > 3900 {
                sample["done"] = serde_json::Value::Null;
            }
        }
        self.service.send_replace(Some((now, preview.position, sample)));
    }

    /// Read-only video progress survives the handoff between two remote sessions.
    pub fn set_speaker_video(&self, show: &crate::show::Show, t: &pb::Telemetry) {
        if show.speaker_video.is_none() && self.speaker_video.borrow().is_none() { return; }
        let update = show.speaker_video.as_ref().zip(t.segment.as_ref()).map(|(clip, segment)| {
            let clock = t.video_start.zip(t.video_end).filter(|_| clip.playing && !t.media_failed);
            // A second service can use identical card IDs and durations.
            // Keep its identity with the frame, even across a delayed send.
            serde_json::json!({"event":"speaker_video","document":segment.rundown_id,
                "video":{"root":clip.root,"item":clip.item,"playing":clip.playing,
                    "duration":clock.map(|(a,b)| (b-a).round() as u32).or(clip.duration),
                    "elapsed":clock.map(|(a,b)| (t.time.min(b)-a) as u32)}})
        });
        self.speaker_video.send_if_modified(|last| {
            if *last == update { return false; }
            *last = update;
            true
        });
    }

    fn register_file(&self, id: &str) {
        use sha2::{Digest, Sha256};
        let source = format!("{:x}", Sha256::digest(format!("presentation:{id}")));
        self.gateway.write().expect("gateway status").sources.insert(id.to_owned(), source);
    }

    fn gateway_config(&self) -> Option<(Url, String)> {
        if let Some(value) = std::env::var_os("MP_ACCESS_GATEWAY") {
            let url = gateway_url(value.to_str()?)?;
            return Some((url, std::env::var("MP_ACCESS_ENROLLMENT").unwrap_or_default()));
        }
        if std::env::var_os("MYPRESENTER_TEST_PROFILE").is_some() { return None; }
        installed_gateway(crate::update::feed().as_deref(), &self.path)
            .map(|url| (url, String::new()))
    }

    pub fn update_originals(&self, docs: &api::Library) {
        self.originals.send_replace(docs.clone());
    }

    /// Only the normal application exit may end a run. A network failure
    /// leaves the gateway locked until a fresh booth profile arrives.
    pub fn shutdown(&self) {
        let Some(stop) = self.shutdown.get() else { return; };
        if !self.gateway.read().is_ok_and(|s| s.connected) { return; }
        let (ack, done) = std::sync::mpsc::channel();
        if stop.try_send(ack).is_ok() {
            let _ = done.recv_timeout(Duration::from_millis(900));
        }
    }

    pub fn start(self: &Arc<Self>, docs: api::Library, imports: PathBuf, preview: crate::draft_output::PreviewWorker) {
        let _ = self.previews.set((imports.clone(), preview));
        let Some((url, auth)) = self.gateway_config() else { return; };
        let (stop, mut shutdown) = tokio::sync::mpsc::channel(1);
        if self.shutdown.set(stop).is_err() { return; }
        plan_edit::Queue::start(self, imports.clone());
        self.update_originals(&docs);
        plan_originals::start(self, imports.clone());
        let mut profile = self.profile.subscribe();
        let endpoint = self.endpoint.subscribe();
        let live = self.live_rundown.subscribe();
        let video = self.speaker_video.subscribe();
        let service = self.service.subscribe();
        let state = self.gateway.clone();
        let attachments = self.attachments();
        let file_worker = Arc::new(Mutex::new(()));
        let browser_operating = self.browser_operating.clone();
        let access = self.clone();
        let _ = std::thread::Builder::new().name("booth access".into()).spawn(move || {
            crate::system::awaited_thread();
            for id in &access.profile.borrow().shared_decks {
                if docs.presentation(id).is_some_and(|p| crate::cue::Cue::speaker_deck(&p.doc)) {
                    access.register_file(id);
                }
            }
            let edits = access.edits.clone();
            crate::import::CanvaSync::restore_links(docs, imports, access);
            lyricref::sources::tls();
            let Ok(runtime) = tokio::runtime::Builder::new_current_thread().enable_all().build() else { return; };
            runtime.block_on(async move {
                loop {
                    let control = connect_gateway(&url, &auth, profile.clone(), endpoint.clone(), state.clone(),
                        &attachments, file_worker.clone(), browser_operating.clone(), live.clone(), video.clone(), service.clone(), &edits, &mut shutdown);
                    tokio::select! {
                        _ = control => {}
                        _ = profile.wait_for(|_| false) => break,
                    }
                    {
                        let mut status = state.write().expect("gateway status");
                        status.connected = false;
                        status.paired = false;
                        status.devices.clear();
                        status.phones = None;
                        status.addresses.clear();
                        status.speakers.clear();
                    }
                    crate::laptop::input().set_code("", "");
                    if shutdown.is_closed() { break; }
                    tokio::select! {
                        _ = tokio::time::sleep(Duration::from_secs(3)) => {}
                        _ = profile.changed() => if profile.has_changed().is_err() { break; },
                    }
                }
            });
        });
    }
}

impl api::BoothAccess for Access {
    fn plan_sync(&self) -> pb::PlanSync {
        if !self.profile.borrow().enabled { return pb::PlanSync::default(); }
        let paused = self.live_rundown.borrow().as_deref().is_some_and(|id| !id.is_empty());
        let gateway = self.gateway.read().expect("gateway status");
        gateway.sync.snapshot(gateway.connected, paused)
    }

    fn share_deck(&self, doc: &engine::model::Presentation) -> bool {
        if doc.id.starts_with("canva-") || !crate::cue::Cue::speaker_deck(doc) { return false; }
        let _lock = self.save_lock.lock().expect("access profile writer");
        let mut profile = self.profile.borrow().clone();
        if !profile.enabled { return false; }
        if profile.shared_decks.insert(doc.id.clone()) {
            if save(&self.path, &profile).is_err() { return false; }
            self.replace_profile(profile);
        }
        self.register_file(&doc.id);
        true
    }

    fn speaker_address(&self, card: &(String, String)) -> Option<String> {
        if !self.profile.borrow().enabled { return None; }
        let status = self.gateway.read().ok()?;
        status.phones.as_ref()?;
        status.speakers.get(card).cloned()
    }

    fn deck_address(&self, id: &str) -> Option<String> {
        if !self.profile.borrow().enabled { return None; }
        let state = self.gateway.read().ok()?;
        state.phones.as_ref()?;
        state.addresses.get(state.sources.get(id)?).cloned()
    }

    fn phone_album(&self, doc: &engine::model::Presentation, live: &pb::Telemetry) -> Option<api::PhoneAlbum> {
        let (dir, preview) = self.previews.get()?;
        phone_images::album(dir, preview.clone(), doc, live)
    }

    fn route_phone(&self, relay: api::PhoneRelay) -> Option<String> {
        if !self.profile.borrow().enabled { return None; }
        let status = self.gateway.read().ok()?;
        let (address, queue) = status.phones.as_ref()?;
        let target = match relay.presentation.as_deref() {
            Some(id) => relay.card.as_ref().and_then(|card| status.speakers.get(card))
                .or_else(|| status.addresses.get(status.sources.get(id)?))?,
            None => address,
        };
        queue.try_send(relay).ok()?;
        Some(target.clone())
    }

    fn status(&self) -> pb::BoothAccess {
        let profile = self.profile.borrow();
        let gateway = self.gateway.read().expect("gateway status");
        let (access_id, passcode) = match &gateway.access_id {
            Some(id) => (id.clone(), profile.pairing_code()),
            None if profile.passcode.len() == 4 => Default::default(),
            None => (profile.access_id.clone(), profile.passcode.clone()),
        };
        // The part after # never leaves the phone or browser that opens the link.
        let plan_link = match &gateway.plan {
            Some(plan) if profile.enabled && gateway.access_id.is_some() => {
                let mut link = plan.clone();
                link.set_fragment(Some(&format!("booth={access_id}&code={passcode}")));
                link.into()
            }
            _ => String::new(),
        };
        pb::BoothAccess {
            enabled: profile.enabled, name: profile.name.clone(), access_id, passcode, plan_link,
            connected: gateway.connected, entries: gateway.entries.clone(), devices: gateway.devices.clone(),
            browser_control: profile.browser_control, browser_operating: self.browser_operating.load(Ordering::Acquire),
        }
    }

    fn update(&self, change: pb::SetBoothAccess) -> Result<pb::BoothAccess, pb::Error> {
        let _save = self.save_lock.lock().expect("access profile writer");
        if change.passcode.is_some() {
            return Err(api::library::error(pb::ErrorCode::BadRequest, "The booth makes its own passcode"));
        }
        let save_profile = change.enabled.is_some() || change.name.is_some() || change.browser_control.is_some();
        if let Some(device) = change.disconnect_device {
            if save_profile || device.len() != 32 || !device.bytes().all(|b| b.is_ascii_hexdigit())
                || !self.gateway.read().expect("gateway status").devices.iter().any(|d| d.id == device) {
                return Err(api::library::error(pb::ErrorCode::BadRequest, "Select one registered device"));
            }
            // Runs on the API's blocking worker, never the output thread. Do not
            // hold the gateway lock across the request or follow redirects.
            let failed = || api::library::error(pb::ErrorCode::Rejected, "The gateway did not confirm removal");
            let (mut url, token) = self.agent_endpoint("devices").ok_or_else(failed)?;
            url.path_segments_mut().map_err(|_| failed())?.push(&device);
            let agent: ureq::Agent = ureq::Agent::config_builder().proxy(None).max_redirects(0)
                .timeout_global(Some(Duration::from_secs(4))).build().into();
            let reply = agent.delete(url.as_str()).header("Authorization", &format!("Bearer {token}"))
                .call().map_err(|_| failed())?;
            if reply.status().as_u16() != 204 { return Err(failed()); }
            self.gateway.write().expect("gateway status").devices.retain(|d| d.id != device);
            return Ok(self.status());
        }
        let mut next = self.profile.borrow().clone();
        if change.new_passcode {
            if save_profile || !next.enabled {
                return Err(api::library::error(pb::ErrorCode::BadRequest, "Turn on remote access, then make a new passcode"));
            }
            let old = next.pairing_code();
            while next.pairing_code() == old || next.passcode.len() != 4 { next.passcode = new_passcode(); }
        }
        let had_control = next.browser_control;
        if let Some(control) = change.browser_control { next.browser_control = control; }
        if let Some(enabled) = change.enabled { next.enabled = enabled; }
        if let Some(name) = change.name {
            let name = name.trim();
            if name.is_empty() || name.chars().count() > 80 || name.chars().any(char::is_control) {
                return Err(api::library::error(pb::ErrorCode::BadRequest, "Use a booth name of 1–80 characters"));
            }
            next.name = name.into();
        }
        if had_control != next.browser_control {
            next.control_epoch = next.control_epoch.wrapping_add(1);
        }
        // Closing the handover does not depend on disk I/O, including after a failed save.
        if !next.browser_control && self.profile.borrow().browser_control {
            self.profile.send_modify(|current| {
                current.browser_control = false;
                current.control_epoch = next.control_epoch;
            });
        }
        if save_profile || change.new_passcode {
            save(&self.path, &next).map_err(|_| api::library::error(pb::ErrorCode::Rejected, "Booth access settings could not be saved"))?;
        }
        self.replace_profile(next);
        Ok(self.status())
    }
}

fn installed_gateway(feed: Option<&str>, profile: &Path) -> Option<Url> {
    if feed != Some("https://mypresenter.app/download/")
        || profile != crate::settings::data_dir().join("settings.access.json") {
        return None;
    }
    gateway_url(GATEWAY)
}

/// The operator app, and the gateway of every copy of the public app
pub(crate) const GATEWAY: &str = "https://access.mypresenter.app";

/// The address of the speakers' pages or of myPlan, as the gateway names it.
fn speaker_pages(origin: &str) -> Option<Url> {
    let mut url = gateway_url(origin)?;
    url.set_scheme(if url.scheme() == "wss" { "https" } else { "http" }).ok()?;
    Some(url)
}

pub(crate) fn gateway_url(value: &str) -> Option<Url> {
    let mut url = Url::parse(value).ok()?;
    if !url.username().is_empty() || url.password().is_some() || url.query().is_some() || url.fragment().is_some() {
        return None;
    }
    let scheme = match url.scheme() {
        "wss" | "https" => "wss",
        "ws" | "http" if matches!(url.host_str(), Some("127.0.0.1" | "[::1]" | "localhost")) => "ws",
        _ => return None,
    };
    url.set_scheme(scheme).ok()?;
    Some(url)
}

#[derive(Deserialize)]
#[serde(tag = "event", rename_all = "snake_case")]
enum GatewayEvent {
    Open { session: String, #[serde(default)] plan: bool, #[serde(default)] operate: bool, control_epoch: Option<u64> },
    Phone { digest: String, body: String },
    CanvaCode { source: String, code: String },
    State {
        #[serde(default, rename = "accessId")] access_id: Option<String>,
        #[serde(default)] devices: Option<Vec<Device>>,
        #[serde(default, rename = "phoneCode")] phone_code: Option<String>,
        #[serde(default, rename = "speakerOrigin")] speaker_origin: Option<String>,
        #[serde(default, rename = "planOrigin")] plan_origin: Option<String>,
        #[serde(default, rename = "speakerLinks")] speakers: Option<Vec<(String, String, String)>>,
        entries: Vec<AuditEntry>,
        #[serde(default, rename = "planNotifications")]
        plan_notifications: bool,
    },
    PlanSync { files: Vec<pb::PlanTransfer> },
    PlanFile { transfer: plan_file::Transfer },
    PlanFilesRemoved { files: Vec<plan_file::Removal> },
    /// The code the speaker types on the gateway's laptop page (laptop.rs).
    LaptopCode { code: String, #[serde(default, rename = "speakerOrigin")] speaker_origin: Option<String> },
    /// A laptop page's WebRTC offer; the answer goes back with the same id. `laptop` names the
    /// page, and `turn` names the gateway's TURN server when it has one.
    LaptopOffer {
        id: String,
        sdp: String,
        #[serde(default)]
        laptop: String,
        #[serde(default)]
        turn: Option<crate::laptop::Turn>,
    },
    /// The WebRTC offer of an operator's browser for a short path beside the relay of `session` (direct.rs).
    /// `near`: that browser has the public address of this booth.
    DirectOffer {
        id: String,
        session: String,
        sdp: String,
        #[serde(default)]
        near: bool,
        #[serde(default)]
        turn: Option<crate::laptop::Turn>,
    },
}

#[derive(Deserialize)]
struct AuditEntry { time: u64, source: String, device: String, ip: String, location: String }

#[derive(Deserialize)]
struct Device { id: String, source: String, name: String, device: String, time: u64 }

// The frame loop publishes the Live document before its clock and video.
// It can switch documents after select! polls the profile but before this
// tick reads a new cue. Keep the cue pending until the gateway knows its owner.
fn after_profile<T>(
    live: &watch::Receiver<Option<String>>, updates: &mut watch::Receiver<T>,
    encode: impl FnOnce(&T) -> String,
) -> Option<String> {
    if !updates.has_changed().ok()? { return None; }
    let body = encode(&updates.borrow_and_update());
    if live.has_changed().ok()? {
        updates.mark_changed();
        return None;
    }
    Some(body)
}

async fn connect_gateway(
    url: &Url, enrollment: &str, mut profiles: watch::Receiver<Profile>,
    endpoint: watch::Receiver<Option<SocketAddr>>, state: Arc<RwLock<GatewayStatus>>,
    attachments: &Path, file_worker: Arc<Mutex<()>>,
    browser_operating: Arc<AtomicBool>, mut live: watch::Receiver<Option<String>>,
    mut video: watch::Receiver<Option<serde_json::Value>>,
    mut service: watch::Receiver<Option<(u32, u64, serde_json::Value)>>, edits: &plan_edit::Queue,
    shutdown: &mut tokio::sync::mpsc::Receiver<ShutdownAck>,
) -> Option<()> {
    let initial = profiles.borrow_and_update().clone();
    let mut request = url.join(&format!("/agent/control/{}", initial.access_id)).ok()?.as_str().into_client_request().ok()?;
    request.headers_mut().insert("authorization", format!("Bearer {}", initial.token).parse().ok()?);
    if !enrollment.is_empty() {
        request.headers_mut().insert("x-booth-enrollment", enrollment.parse().ok()?);
    }
    let (mut control, _) = tokio::time::timeout(Duration::from_secs(8), connect_async_with_config(request, None, true)).await.ok()?.ok()?;
    let mut heartbeat = tokio::time::interval(Duration::from_secs(10));
    let mut sessions = JoinSet::new();
    let mut files = JoinSet::new();
    let mut answers = JoinSet::new();
    // Where each browser's relay takes its short path. A relay that has ended refuses it.
    let mut paths: std::collections::HashMap<String, tokio::sync::mpsc::Sender<crate::direct::Direct>> = std::collections::HashMap::new();
    let mut plan_notifications = false;
    let mut sync_supported = false;
    let mut last_progress = Vec::new();
    let (register, mut phone_requests) = tokio::sync::mpsc::channel::<api::PhoneRelay>(2);
    let mut phone: Option<api::PhoneRelay> = None;
    let mut registration = tokio::time::interval(Duration::from_millis(250));
    // A newly connected gateway has not seen a stationary cue yet.
    video.mark_changed();
    let mut requested = std::collections::HashMap::new();
    let mut remote = url.join("/remote").ok()?;
    remote.set_scheme(if url.scheme() == "wss" { "https" } else { "http" }).ok()?;
    let mut laptop_asked = false;
    let packet = |digest: &str, body: &str| Message::text(
        serde_json::json!({"event":"phone","digest":digest,"body":body}).to_string());
    let (changed, mut changes) = watch::channel(());
    let observer = observe_plans(endpoint.clone(), profiles.clone(), changed);
    tokio::pin!(observer);
    let mut notify_at = None;
    loop {
        tokio::select! {
            biased;
            request = shutdown.recv() => {
                use tokio_tungstenite::tungstenite::protocol::{CloseFrame, frame::coding::CloseCode};
                let ack = request?;
                shutdown.close();
                control.close(Some(CloseFrame { code: CloseCode::Normal, reason: "booth shutdown".into() })).await.ok()?;
                let _ = tokio::time::timeout(Duration::from_millis(700), async {
                    while let Some(Ok(frame)) = control.next().await {
                        if frame.is_close() { break; }
                    }
                }).await;
                let _ = ack.send(());
                return Some(());
            }
            changed = profiles.changed() => {
                changed.ok()?;
                let p = profiles.borrow_and_update().clone();
                if !p.enabled {
                    notify_at = None;
                    phone = None;
                    laptop_asked = false;
                    crate::laptop::input().set_code("", "");
                    state.write().ok()?.sync = plan_sync::Status::default();
                    last_progress.clear();
                    sync_supported = false;
                }
                let update = profile_message(&p, live.borrow_and_update().as_deref())?;
                control.send(update).await.ok()?;
            }
            changed = live.changed() => {
                changed.ok()?;
                let update = profile_message(&profiles.borrow(), live.borrow_and_update().as_deref())?;
                control.send(update).await.ok()?;
            }
            _ = async { if let Some(when) = notify_at { tokio::time::sleep_until(when).await; } }, if notify_at.is_some() => {
                notify_at = None;
                if profiles.borrow().enabled {
                    control.send(Message::Text(r#"{"event":"plans_changed"}"#.into())).await.ok()?;
                }
            }
            _ = heartbeat.tick() => {
                let p = profiles.borrow_and_update().clone();
                let update = profile_message(&p, live.borrow_and_update().as_deref())?;
                control.send(update).await.ok()?;
                if p.enabled && !laptop_asked {
                    control.send(Message::Text(r#"{"event":"laptop_code"}"#.into())).await.ok()?;
                    laptop_asked = true;
                }
            }
            _ = registration.tick(), if profiles.borrow().enabled => {
                if sync_supported {
                    let active = state.read().ok()?.sync.active();
                    if active != last_progress {
                        let files: Vec<_> = active.iter().map(|f| serde_json::json!({
                            "id": f.id, "version": f.version, "outgoing": f.outgoing,
                            "transferred": f.transferred
                        })).collect();
                        control.send(Message::text(serde_json::json!({
                            "event": "plan_progress", "files": files
                        }).to_string())).await.ok()?;
                        last_progress = active;
                    }
                }
                if let Some(body) = after_profile(&live, &mut service, |sample| {
                    sample.as_ref().map(|(_, _, v)| v.to_string())
                        .unwrap_or_else(|| r#"{"event":"service"}"#.into())
                }) {
                    if body.len() <= 4096 { control.send(Message::text(body)).await.ok()?; }
                }
                if let Some(body) = after_profile(&live, &mut video, |sample| {
                    sample.as_ref().map(|v| v.to_string())
                        .unwrap_or_else(|| r#"{"event":"speaker_video","video":null}"#.into())
                }) {
                    control.send(Message::text(body)).await.ok()?;
                }
                let next = {
                    let status = state.read().ok()?;
                    status.phones.as_ref().and_then(|_| status.sources.iter()
                        .find(|(id, key)| requested.get(*id) != Some(*key))
                        .map(|(id, key)| (id.clone(), key.clone())))
                };
                if let Some((id, source)) = next {
                    control.send(Message::text(serde_json::json!({"event":"canva_code","source":source,"presentation":id}).to_string())).await.ok()?;
                    requested.insert(id, source);
                }
            }
            Some(new) = phone_requests.recv() => {
                if profiles.borrow().enabled && !new.incoming.is_closed() {
                    let open = match &new.presentation {
                        Some(id) => {
                            let source = state.read().ok()?.sources.get(id).cloned().unwrap_or_else(|| "speaker".into());
                            format!("open {source}")
                        }
                        None => "open".into(),
                    };
                    control.send(Message::text(serde_json::json!({
                        "event":"phone", "digest":new.digest, "body":open, "card":new.card
                    }).to_string())).await.ok()?;
                    if new.presentation.is_some() {
                        tokio::spawn(phone_images::publish(url.clone(), new.digest.clone(), new.pictures.clone()));
                    }
                    phone = Some(new);
                }
            }
            body = async { phone.as_mut()?.outgoing.recv().await }, if phone.is_some() => {
                control.send(packet(&phone.as_ref()?.digest, body.as_deref().unwrap_or("stop"))).await.ok()?;
                if body.is_none() { phone = None; }
            }
            packet = control.next() => match packet?.ok()? {
                Message::Text(text) => match serde_json::from_str(&text).ok()? {
                    GatewayEvent::Open { session, plan, operate, control_epoch } if profiles.borrow().enabled && sessions.len() < 4 => {
                        let Some(addr) = *endpoint.borrow() else { continue; };
                        let operator = if !plan && operate {
                            control_epoch.map(|epoch| (browser_operating.clone(), epoch))
                        } else { None };
                        let (path, direct) = tokio::sync::mpsc::channel(1);
                        paths.retain(|_, relay| !relay.is_closed());
                        if !plan { paths.insert(session.clone(), path); }
                        sessions.spawn(relay(url.clone(), session, addr, profiles.clone(), plan, operator, direct));
                    }
                    GatewayEvent::CanvaCode { source, code } => {
                        if let [first, rest @ ..] = code.as_bytes()
                            && first.is_ascii_lowercase() && rest.len() == 3 && rest.iter().all(u8::is_ascii_digit)
                            && requested.values().any(|key| key == &source) {
                            remote.set_path(&format!("/{code}"));
                            state.write().ok()?.addresses.insert(source, remote.to_string());
                        }
                    }
                    GatewayEvent::Phone { digest, body } => {
                        if let Some(active) = &phone && active.digest == digest
                            && (body == "stop" || !profiles.borrow().enabled || body.len() > 128
                                || active.incoming.try_send(body).is_err())
                        {
                            phone = None;
                        }
                    }
                    GatewayEvent::State { entries, access_id, devices, plan_notifications: supported, phone_code, speaker_origin, plan_origin, speakers } => {
                        if let Some(pages) = speaker_origin.as_deref().and_then(speaker_pages) { remote = pages; }
                        plan_notifications |= supported;
                        let mut current = state.write().expect("gateway status");
                        if let Some(id) = access_id.filter(|id| id.len() == 6 && id.bytes().all(|b| b.is_ascii_alphanumeric())) {
                            current.access_id = Some(id);
                        }
                        current.plan = plan_origin.as_deref().and_then(speaker_pages);
                        if let Some(devices) = devices {
                            current.devices = devices.into_iter().map(|d| pb::BoothDevice {
                                id: d.id, source: d.source, name: d.name, device: d.device, time: d.time,
                            }).collect();
                        }
                        current.connected = true;
                        // Only a paired booth gets this flag. A waiting one also gets a state.
                        if supported && !current.paired {
                            current.paired = true;
                            edits.notify();
                        }
                        if let Some(links) = speakers {
                            current.speakers.clear();
                            for (doc, item, code) in links {
                                if let [first, rest @ ..] = code.as_bytes()
                                    && first.is_ascii_lowercase() && rest.len() == 3 && rest.iter().all(u8::is_ascii_digit) {
                                    remote.set_path(&format!("/{code}"));
                                    current.speakers.insert((doc, item), remote.to_string());
                                }
                            }
                        }
                        if let Some(phone_code) = phone_code {
                            current.phones = match phone_code.as_bytes() {
                                [first, rest @ ..] if first.is_ascii_lowercase() && rest.len() == 3
                                    && rest.iter().all(u8::is_ascii_digit) => {
                                        remote.set_path(&format!("/{phone_code}"));
                                        Some((remote.to_string(), register.clone()))
                                    }
                                _ => None,
                            };
                        }
                        current.entries = entries.into_iter().take(80).map(|entry| pb::BoothAccessEntry {
                            time: entry.time, source: entry.source, device: entry.device, ip: entry.ip, location: entry.location,
                        }).collect();
                    }
                    GatewayEvent::PlanSync { files } if profiles.borrow().enabled => {
                        sync_supported = true;
                        state.write().ok()?.sync.queue = files;
                    }
                    GatewayEvent::PlanFile { transfer } if profiles.borrow().enabled && files.is_empty() => {
                        let state = state.clone();
                        let on_air = live.clone();
                        let profiles = profiles.clone();
                        let url = url.clone();
                        let folder = attachments.to_owned();
                        let worker = file_worker.clone();
                        files.spawn_blocking(move || {
                            let Ok(_job) = worker.try_lock() else { return Vec::new(); };
                            let initial = profiles.borrow().clone();
                            let permitted = || {
                                let live = profiles.borrow();
                                live.enabled && live.passcode == initial.passcode
                                    && !on_air.borrow().as_deref().is_some_and(|doc| !doc.is_empty())
                            };
                            if permitted() {
                                crate::system::beside_live(|| transfer.receive(
                                    &url, &folder, &initial.access_id, &initial.token, permitted, &state,
                                ));
                            }
                            Vec::new()
                        });
                    }
                    GatewayEvent::PlanFilesRemoved { files: removed }
                        if profiles.borrow().enabled && files.is_empty() && removed.len() <= 32 => {
                        let folder = attachments.to_owned();
                        let profiles = profiles.clone();
                        let worker = file_worker.clone();
                        files.spawn_blocking(move || {
                            let Ok(_job) = worker.try_lock() else { return Vec::new(); };
                            let initial = profiles.borrow().clone();
                            crate::system::beside_live(|| removed.into_iter().filter_map(|entry| {
                                let live = profiles.borrow().clone();
                                if !live.enabled || live.passcode != initial.passcode { return None; }
                                entry.apply(&folder).ok()
                            }).collect::<Vec<String>>())
                        });
                    }
                    GatewayEvent::LaptopCode { code, speaker_origin } if code.len() == 4 && code.bytes().all(|b| b.is_ascii_digit()) => {
                        if let Some(pages) = speaker_origin.as_deref().and_then(speaker_pages) { remote = pages; }
                        let mut page = remote.join("/laptop").ok()?;
                        page.set_query(Some(&format!("code={code}")));
                        crate::laptop::input().set_code(&code, page.as_str());
                    }
                    GatewayEvent::LaptopOffer { id, sdp, laptop, turn } if id.len() <= 64 && laptop.len() <= 64 => {
                        // Sockets, a DTLS key and up to 0.6 s for this PC's public address.
                        answers.spawn_blocking(move || match crate::laptop::input().offer(&sdp, &laptop, turn.as_ref()) {
                            Ok(sdp) => serde_json::json!({"event":"laptop_answer","id":id,"sdp":sdp}),
                            Err(error) => serde_json::json!({"event":"laptop_answer","id":id,"error":error}),
                        });
                    }
                    GatewayEvent::DirectOffer { id, session, sdp, near, turn } if id.len() <= 64 => {
                        let relay = paths.get(&session).cloned();
                        answers.spawn_blocking(move || {
                            let made = relay.ok_or("off").and_then(|relay| {
                                let (sdp, path) = crate::direct::answer(&sdp, near, turn.as_ref())?;
                                relay.try_send(path).map_err(|_| "off")?;
                                Ok(sdp)
                            });
                            match made {
                                Ok(sdp) => serde_json::json!({"event":"direct_answer","id":id,"sdp":sdp}),
                                Err(error) => serde_json::json!({"event":"direct_answer","id":id,"error":error}),
                            }
                        });
                    }
                    _ => {}
                },
                Message::Ping(_) => control.flush().await.ok()?,
                Message::Close(_) => return None,
                _ => {}
            },
            _ = sessions.join_next(), if !sessions.is_empty() => {}
            answer = answers.join_next(), if !answers.is_empty() => {
                if let Some(Ok(reply)) = answer {
                    control.send(Message::text(reply.to_string())).await.ok()?;
                }
            }
            completed = files.join_next(), if !files.is_empty() => {
                if let Some(Ok(ids)) = completed && !ids.is_empty() {
                    let ack = serde_json::json!({"event":"plan_files_removed","ids":ids});
                    control.send(Message::Text(ack.to_string().into())).await.ok()?;
                }
            }
            _ = &mut observer, if plan_notifications => return None,
            signal = changes.changed(), if plan_notifications => {
                signal.ok()?;
                if profiles.borrow().enabled && notify_at.is_none() {
                    notify_at = Some(tokio::time::Instant::now() + Duration::from_millis(150));
                }
            }
        }
    }
}

async fn observe_plans(
    mut endpoint: watch::Receiver<Option<SocketAddr>>,
    mut profiles: watch::Receiver<Profile>,
    changed: watch::Sender<()>,
) -> Option<()> {
    loop {
        profiles.wait_for(|p| p.enabled).await.ok()?;
        let address = (*endpoint.wait_for(|addr| addr.is_some()).await.ok()?)?;
        tokio::select! {
            _ = observe_core_plans(address, &changed) => {}
            _ = profiles.wait_for(|p| !p.enabled) => continue,
            _ = endpoint.wait_for(|addr| *addr != Some(address)) => continue,
        }
        tokio::select! {
            _ = tokio::time::sleep(Duration::from_secs(2)) => {}
            _ = profiles.wait_for(|p| !p.enabled) => {}
            _ = endpoint.wait_for(|addr| *addr != Some(address)) => {}
        }
    }
}

async fn observe_core_plans(address: SocketAddr, changed: &watch::Sender<()>) -> Option<()> {
    let (mut local, _) = tokio::time::timeout(
        Duration::from_secs(4), connect_async(format!("ws://{address}/api"))
    ).await.ok()?.ok()?;
    local.send(Message::Text(
        r#"{"hello":{"client":"myPlan changes","protocolMajor":1,"protocolMinor":14}}"#.into()
    )).await.ok()?;
    while let Some(packet) = local.next().await {
        match packet.ok()? {
            Message::Text(frame) if plan_changed(&frame) => changed.send(()).ok()?,
            Message::Ping(_) => local.flush().await.ok()?,
            Message::Close(_) => break,
            _ => {}
        }
    }
    None
}

fn plan_changed(frame: &str) -> bool {
    use serde::de::IgnoredAny;
    #[derive(Deserialize)]
    struct Envelope { event: Option<Event> }
    #[derive(Deserialize)]
    #[serde(rename_all = "camelCase")]
    struct Event {
        rundown_changed: Option<IgnoredAny>,
        template_changed: Option<IgnoredAny>,
        presentation_changed: Option<IgnoredAny>,
        presentation_removed: Option<IgnoredAny>,
        media_shelf_changed: Option<IgnoredAny>,
    }
    serde_json::from_str::<Envelope>(frame).ok().and_then(|frame| frame.event).is_some_and(|event|
        event.rundown_changed.is_some() || event.template_changed.is_some()
            || event.presentation_changed.is_some() || event.presentation_removed.is_some()
            || event.media_shelf_changed.is_some()
    )
}

fn profile_message(p: &Profile, live: Option<&str>) -> Option<Message> {
    Some(Message::Text(serde_json::to_string(&serde_json::json!({
        "enabled":p.enabled,"name":p.name,"passcode":p.passcode,"pairingCode":p.pairing_code(),"planFiles":true,
        "frameRate":p.frame_rate.to_string(),"liveRundown":live,
        "planFeatures":["scripture","librarySearch","rundownFiles","fileRemoval","pptx","slidePreview","cardPreview","canva","canvaPackages","googleSlides","planMaterials","planSync","lyricEdits","lyricPreview","lyricStructure","lyricMerge","lyricDelete","laptop","direct"],
        "browserControl":p.browser_control,"controlEpoch":p.control_epoch
    })).ok()?.into()))
}

struct Operator(Arc<AtomicBool>);
impl Operator {
    fn claim(state: Arc<AtomicBool>) -> Option<Self> {
        state.compare_exchange(false, true, Ordering::AcqRel, Ordering::Acquire).ok()?;
        Some(Self(state))
    }
}
impl Drop for Operator {
    fn drop(&mut self) { self.0.store(false, Ordering::Release); }
}

type Tunnel = tokio_tungstenite::WebSocketStream<tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>>;

/// A Live command counts only this long after the last beat that its browser had an answer to. The browser stops
/// its controls earlier, so what comes later waited in a line that stood still.
const TOO_LATE: Duration = Duration::from_secs(5);

/// The beats of one browser: each second a request without a body.
#[derive(Default)]
struct Beats(std::collections::VecDeque<(u64, std::time::Instant)>);

impl Beats {
    fn heard(&mut self, id: u64, now: std::time::Instant) {
        if self.0.len() == 16 { self.0.pop_front(); }
        self.0.push_back((id, now));
    }

    /// An older browser program names no beat.
    fn in_time(&self, beat: u64, now: std::time::Instant) -> bool {
        beat == 0 || self.0.iter().any(|(id, at)| *id == beat && now.duration_since(*at) <= TOO_LATE)
    }
}

/// How long the line to the gateway may stand still. A packet that comes late does less harm than a new connection.
const STANDSTILL: Duration = Duration::from_secs(10);
/// What may wait for a relay that stands still while the short path goes on: answers and positions, and less of
/// the scenes. Pictures wait for the relay itself, so they never stand in front of an answer.
const ANSWERS: usize = 2 * 1024 * 1024;
const SCENES: usize = 128 * 1024;

/// Frames to the browser. The relay carries each one, and a short path a copy (direct.rs). A task of its own
/// writes to the relay, so that a line that stands still holds up no command of the browser.
struct ToBrowser {
    relay: tokio::sync::mpsc::UnboundedSender<Message>,
    writer: JoinSet<()>,
    waiting: Arc<(std::sync::atomic::AtomicUsize, tokio::sync::Notify)>,
    sent: u32,
    direct: Option<crate::direct::Sending>,
}

impl ToBrowser {
    fn new(mut line: impl Sink<Message> + Send + Unpin + 'static) -> Self {
        let (relay, mut frames) = tokio::sync::mpsc::unbounded_channel::<Message>();
        let waiting = Arc::<(std::sync::atomic::AtomicUsize, tokio::sync::Notify)>::default();
        let mut writer = JoinSet::new();
        let written = waiting.clone();
        writer.spawn(async move {
            while let Some(frame) = frames.recv().await {
                let size = frame.len();
                if !matches!(tokio::time::timeout(STANDSTILL, line.send(frame)).await, Ok(Ok(()))) { return; }
                written.0.fetch_sub(size, Ordering::AcqRel);
                written.1.notify_one();
            }
        });
        Self { relay, writer, waiting, sent: 0, direct: None }
    }

    /// Without a short path only one frame waits: telemetry keeps its latest value while nobody reads it.
    fn room(&self, most: usize) -> bool {
        let waiting = self.waiting.0.load(Ordering::Acquire);
        waiting == 0 || waiting < most && self.direct.as_ref().is_some_and(crate::direct::Sending::is_open)
    }

    /// Returns when the relay has taken a frame, and None when it has ended.
    async fn written(&mut self) -> Option<()> {
        tokio::select! {
            _ = self.writer.join_next() => None,
            () = self.waiting.1.notified() => Some(()),
        }
    }

    fn send(&mut self, message: Message) -> Option<()> {
        if let Message::Binary(frame) = &message {
            if let Some(direct) = &self.direct { direct.copy(self.sent, frame); }
            self.sent = self.sent.wrapping_add(1);
        }
        self.waiting.0.fetch_add(message.len(), Ordering::AcqRel);
        self.relay.send(message).ok()
    }
}

/// Frames from the browser, each once and in order, from the path that brings it first.
struct FromBrowser {
    relay: futures_util::stream::SplitStream<Tunnel>,
    order: crate::direct::InOrder,
    direct: Option<crate::direct::Receiving>,
}

impl FromBrowser {
    /// Safe to drop between frames: what has arrived is in `order`.
    async fn next(&mut self) -> Option<Result<Message, tungstenite::Error>> {
        loop {
            if let Some(frame) = self.order.pop() { return Some(Ok(Message::Binary(frame))); }
            tokio::select! {
                biased;
                message = self.relay.next() => match message? {
                    Ok(Message::Binary(frame)) => self.order.relayed(frame),
                    other => return Some(other),
                },
                copy = async { self.direct.as_mut()?.next().await }, if self.direct.is_some() => match copy {
                    Some((number, frame)) => self.order.copied(number, frame),
                    None => self.direct = None,
                },
            }
        }
    }
}

async fn relay(url: Url, session: String, addr: SocketAddr, mut profiles: watch::Receiver<Profile>, plan: bool, operator: Option<(Arc<AtomicBool>, u64)>,
               mut shorter: tokio::sync::mpsc::Receiver<crate::direct::Direct>) -> Option<()> {
    let initial = profiles.borrow_and_update().clone();
    if !initial.enabled { return None; }
    let _operator = operator.filter(|(_, epoch)| initial.browser_control && *epoch == initial.control_epoch)
        .and_then(|(state, _)| Operator::claim(state));
    let operating = _operator.is_some();
    let mut request = url.join("/agent/core").ok()?.as_str().into_client_request().ok()?;
    request.headers_mut().insert("authorization", format!("Bearer {}", initial.token).parse().ok()?);
    request.headers_mut().insert("x-booth-session", session.parse().ok()?);
    // A cue is a small packet. Do not wait for another write or a delayed TCP acknowledgement.
    let (upstream, _) = tokio::time::timeout(Duration::from_secs(4),
        connect_async_with_config(request, None, true)).await.ok()?.ok()?;
    let (upstream, browser) = upstream.split();
    let mut upstream = ToBrowser::new(upstream);
    let mut browser = FromBrowser { relay: browser, order: Default::default(), direct: None };
    let (mut local, _) = tokio::time::timeout(Duration::from_secs(4),
        connect_async_with_config(format!("ws://{addr}/api"), None, true)).await.ok()?.ok()?;
    let mut hello_seen = false;
    let mut last_request = 0;
    let mut paths = web_policy::Paths::of_this_core();
    let mut beats = Beats::default();
    let mut previews = WebPreviews::default();
    let preview_ready = previews.ready.clone();
    let mut outbound_previews = std::collections::VecDeque::new();
    // Pictures for the scenes of this browser. They go in parts between everything else.
    let mut pictures: JoinSet<Option<Vec<u8>>> = JoinSet::new();
    let mut picture_parts = std::collections::VecDeque::new();
    let mut picture_streams = 0;
    let mut jobs = JoinSet::new();
    let mut requests = RequestBudget::default();
    let mut plan_snapshot = None;
    let mut plan_picture: Option<plan_preview::Selection> = None;
    loop {
        tokio::select! {
            biased;
            changed = profiles.changed() => {
                changed.ok()?;
                let p = profiles.borrow_and_update();
                if !p.enabled || p.passcode != initial.passcode
                    || operating && (!p.browser_control || p.control_epoch != initial.control_epoch) { return None; }
            }
            // A newer path takes the place of the one before it, which ends then.
            Some(path) = shorter.recv() => (upstream.direct, browser.direct) = path.split(),
            msg = browser.next() => match msg?.ok()? {
                Message::Binary(bytes) if !plan => {
                    if bytes.len() > 2 * 1024 * 1024 || !requests.take() { return None; }
                    let allowed_now = {
                        let live = profiles.borrow();
                        live.enabled && live.passcode == initial.passcode
                            && (!operating || live.browser_control && live.control_epoch == initial.control_epoch)
                    };
                    if !allowed_now { return None; }
                    let mut message = pb::ClientMessage::decode(bytes).ok()?;
                    match message.msg.as_mut()? {
                        pb::client_message::Msg::Hello(hello) if !hello_seen => {
                            hello_seen = true;
                            hello.client = "myPresenter Web".into();
                            // A new bridge needs a full list of authorized media before it accepts edits.
                            if operating { hello.resume_session.clear(); }
                        }
                        pb::client_message::Msg::Request(request) if hello_seen => {
                            if request.id <= last_request { return None; }
                            last_request = request.id;
                            let now = std::time::Instant::now();
                            if request.body.is_none() {
                                beats.heard(request.id, now);
                                upstream.send(Message::Binary(done(request.id).into()))?;
                                continue;
                            }
                            if matches!(request.body, Some(pb::request::Body::Live(_))) && !beats.in_time(request.beat, now) {
                                upstream.send(Message::Binary(error(request.id, pb::ErrorCode::CoreUnavailable, "The command came too late").into()))?;
                                continue;
                            }
                            if let Some(pb::request::Body::SetPreviews(asked)) = request.body.as_mut() {
                                if !previews.ask(request.id, asked) {
                                    upstream.send(Message::Binary(refused(request.id, "Select up to four output previews").into()))?;
                                    continue;
                                }
                                // Scenes stay: a browser has to get everything that counts as sent.
                                outbound_previews.retain(|m: &pb::ServerMessage| matches!(m.msg, Some(pb::server_message::Msg::WebScene(_))));
                            } else if !paths.prepare(request.body.as_mut()?, operating) {
                                upstream.send(Message::Binary(refused(request.id, "This action requires the booth operator").into()))?;
                                continue;
                            } else if matches!(request.body.as_ref(), Some(pb::request::Body::ImportPlanAttachment(_) | pb::request::Body::ImportDeck(_) | pb::request::Body::ImportMedia(_))) {
                                paths.begin_import(request.id);
                            }
                        }
                        _ => return None,
                    }
                    local.send(Message::Binary(message.encode_to_vec().into())).await.ok()?;
                }
                Message::Text(text) if plan => {
                    let value: serde_json::Value = serde_json::from_str(&text).ok()?;
                    if plan_picture.is_some() { return None; }
                    let value = if value["request"].get("previewSlide").is_some() {
                        let (selection, read) = plan_preview::select(&value, plan_snapshot.as_deref())?;
                        plan_picture = Some(selection);
                        read
                    } else {
                        if !plan_request(&value) { return None; }
                        value
                    };
                    local.send(Message::Text(value.to_string().into())).await.ok()?;
                }
                Message::Ping(mark) => upstream.send(Message::Pong(mark))?,
                Message::Close(_) => return None,
                _ => {}
            },
            // A slow upload must not stop us reading the next cue. Commands go between pictures.
            result = upstream.written() => result?,
            msg = local.next(), if upstream.room(ANSWERS) => match msg?.ok()? {
                Message::Binary(bytes) if !plan => {
                    let message = pb::ServerMessage::decode(bytes.clone()).ok()?;
                    if operating {
                        paths.observe(&message);
                    } else {
                        paths.observe_monitor(&message);
                    }
                    let bytes = web_response(message, bytes, operating, &mut previews);
                    upstream.send(Message::Binary(bytes))?;
                }
                Message::Text(text) if plan => {
                    // Only a snapshot received on the local connection may supply
                    // a card's paths, segment layers, preset and verse breaks.
                    if text.starts_with(r#"{"snapshot":"#) {
                        plan_snapshot = Some(text.clone());
                    }
                    if let Some(picture) = &mut plan_picture {
                        let message: serde_json::Value = serde_json::from_str(&text).ok()?;
                        if let Some(response) = message.get("response") {
                            if let Some(read) = picture.after_presets(response) {
                                local.send(Message::Text(read.to_string().into())).await.ok()?;
                                continue;
                            }
                            match picture.render(response) {
                                Ok(render) => local.send(Message::Text(render.to_string().into())).await.ok()?,
                                Err(reason) => {
                                    let error = serde_json::json!({"response":{"id":"1","error":{"message":reason}}});
                                    upstream.send(Message::Text(error.to_string().into()))?;
                                }
                            }
                            plan_picture = None;
                            continue;
                        }
                    }
                    upstream.send(Message::Text(text))?;
                }
                Message::Ping(_) => local.flush().await.ok()?,
                Message::Close(_) => return None,
                _ => {}
            },
            _ = preview_ready.notified(), if !plan && jobs.is_empty() && outbound_previews.is_empty() && !previews.sources.is_empty() => {
                let (sources, scenes, sent) = (previews.sources.clone(), previews.scenes.clone(), previews.sent.clone());
                let version = previews.version;
                jobs.spawn_blocking(move || {
                    // Pictures first: one that arrives after a scene means that the scene ended.
                    let frames: Vec<_> = sources.iter().filter_map(|source| source.read()).collect();
                    (version, scenes.iter().filter_map(|scene| scene.read(&sent)).collect::<Vec<_>>(), frames)
                });
            }
            picture = pictures.join_next(), if !pictures.is_empty() => {
                if let Some(Ok(Some(data))) = picture {
                    picture_streams += 1;
                    picture_parts.extend(web_preview::parts(&data, picture_streams));
                }
            }
            frame = jobs.join_next(), if !jobs.is_empty() => {
                let Some(Ok((version, messages, frames))) = frame else { continue; };
                if version == previews.version {
                    outbound_previews.extend(frames.into_iter().map(|f| pb::ServerMessage { msg: Some(pb::server_message::Msg::WebPreviewFrame(f)) }));
                }
                for message in messages {
                    outbound_previews.extend(web_preview::parts(&message.bytes, 0));
                    for content in message.pictures { pictures.spawn_blocking(move || crate::web_scene::picture(&content)); }
                }
            }
            _ = std::future::ready(()), if !(outbound_previews.is_empty() && picture_parts.is_empty())
                && upstream.room(if matches!(outbound_previews.front(), Some(pb::ServerMessage { msg: Some(pb::server_message::Msg::WebScene(_)) })) { SCENES } else { 0 }) => {
                let message = outbound_previews.pop_front().or_else(|| picture_parts.pop_front())?;
                upstream.send(Message::Binary(message.encode_to_vec().into()))?;
            }
        }
    }
}

struct RequestBudget {
    window: std::time::Instant,
    count: u32,
}
impl Default for RequestBudget {
    fn default() -> Self { Self { window: std::time::Instant::now(), count: 0 } }
}
impl RequestBudget {
    fn take(&mut self) -> bool {
        if self.window.elapsed() >= Duration::from_secs(1) { *self = Self::default(); }
        self.count += 1;
        self.count <= 48
    }
}

#[derive(Default)]
struct WebPreviews {
    pending: Option<u64>,
    sources: Vec<Arc<web_preview::Source>>,
    /// The screens that this browser draws itself, and what it has of them.
    scenes: Vec<Arc<web_preview::Scene>>,
    sent: Arc<std::sync::Mutex<crate::web_scene::Sent>>,
    ready: Arc<tokio::sync::Notify>,
    version: u64,
}

impl WebPreviews {
    fn ask(&mut self, id: u64, asked: &mut pb::SetPreviews) -> bool {
        use pb::live_command::Cmd;
        if self.pending.is_some() || asked.previews.len() > web_preview::COUNT
            || asked.previews.iter().any(|p| p.screen_id.len() > 128 || p.width == 0 || p.height == 0
                || p.next.len() > 2 || p.next.iter().any(|c| !matches!(c.cmd, Some(Cmd::GoSlide(_) | Cmd::GoItem(_) | Cmd::GoItemId(_)))))
        {
            return false;
        }
        for p in &mut asked.previews {
            p.width = p.width.min(crate::preview::WEB_WIDTH);
            p.height = p.height.min(crate::preview::WEB_HEIGHT);
            // Slow clients can ask for a smaller burst. The operator can
            // never raise the server ceiling or affect physical outputs.
            p.max_fps = if p.max_fps.is_finite() && p.max_fps > 0.0 {
                p.max_fps.clamp(1.0, crate::preview::WEB_CUE_FPS)
            } else {
                crate::preview::WEB_CUE_FPS
            };
        }
        self.pending = Some(id);
        self.version += 1;
        self.sources.clear();
        self.scenes.clear();
        if let Ok(mut sent) = self.sent.lock() { sent.renew(); }
        true
    }
}

fn web_response(
    mut message: pb::ServerMessage, bytes: tungstenite::Bytes, operating: bool, previews: &mut WebPreviews,
) -> tungstenite::Bytes {
    use pb::server_message::Msg;
    match message.msg.as_mut() {
        Some(Msg::Welcome(welcome)) => {
            welcome.read_only = !operating;
            welcome.web_previews = true;
            message.encode_to_vec().into()
        }
        Some(Msg::Response(r)) if matches!(r.result, Some(pb::response::Result::Usage(_))) => {
            if let Some(pb::response::Result::Usage(u)) = r.result.as_mut() {
                for mask in &mut u.masks { mask.path.clear(); }
            }
            message.encode_to_vec().into()
        }
        Some(Msg::Response(r)) if Some(r.id) == previews.pending => {
            previews.pending = None;
            if let Some(pb::response::Result::Previews(info)) = r.result.as_mut() {
                for (index, p) in info.previews.iter_mut().take(web_preview::COUNT).enumerate() {
                    if p.name.is_empty() { continue; }
                    let name = format!("{}:{index}", r.id);
                    if p.scene != 0 && let Some(scene) = web_preview::Scene::new(name.clone(), p, &previews.ready) { previews.scenes.push(scene); } else { p.scene = 0; }
                    if let Some(source) = web_preview::Source::new(name.clone(), p, &previews.ready) {
                        previews.sources.push(source);
                        p.name = name;
                    } else {
                        p.name.clear();
                    }
                }
                return message.encode_to_vec().into();
            }
            bytes
        }
        _ => bytes,
    }
}

/// A PIC prepares a rundown. This channel cannot switch cues, read machine settings,
/// or import files by referencing a path on the booth. It deletes only one exact revision of a
/// rundown: the gateway allows that for rundowns the operator never changed (protocol 1.73).
fn plan_request(value: &serde_json::Value) -> bool {
    let Some(frame) = value.as_object().filter(|frame| frame.len() == 1) else { return false; };
    if let Some(hello) = frame.get("hello") {
        return hello.is_object() && hello.get("telemetry").and_then(|x| x.as_bool()) != Some(true);
    }
    let Some(request) = frame.get("request").and_then(|r| r.as_object()).filter(|r| r.len() == 2 && r.contains_key("id")) else { return false; };
    // Only the preparation operations below may cross the myPlan channel.
    let short = |body: &serde_json::Value, key: &str, max: usize| {
        body.get(key).and_then(|v| v.as_str()).is_some_and(|s|
            !s.trim().is_empty() && s.chars().count() <= max && !s.chars().any(char::is_control))
    };
    let shape = |body: &serde_json::Value, allowed: &[&str]| {
        body.as_object().is_some_and(|fields| fields.keys().all(|k| allowed.contains(&k.as_str())))
    };
    if let Some(body) = request.get("importDeck") {
        return shape(body, &["library","canvaUrl"]) && body["library"] == "PPT"
            && body["canvaUrl"].as_str().is_some_and(|url| crate::import::canva::parse(url).is_ok());
    }
    if let Some(body) = request.get("listMedia") { return shape(body, &[]); }
    if let Some(body) = request.get("importPlanAttachment") {
        let file = |id: &serde_json::Value| id.as_str().is_some_and(|v|
            v.len() == 32 && v.bytes().all(|b| b.is_ascii_hexdigit()));
        let card = &body["card"];
        if !shape(card, &["documentId", "itemId"]) || !short(card, "documentId", 96) || !short(card, "itemId", 128) {
            return false;
        }
        return if let Some(images) = body.get("imageSlides") {
            shape(body, &["card", "imageSlides", "imageTitle"]) && short(body, "imageTitle", 160)
                && images.as_array().is_some_and(|rows| (1..=100).contains(&rows.len()) && rows.iter().all(|r|
                    shape(r, &["id", "version"]) && file(&r["id"]) && file(&r["version"])))
        } else {
            shape(body, &["card", "attachmentId", "version"]) && file(&body["attachmentId"]) && file(&body["version"])
        };
    }
    if let Some(body) = request.get("listBibles") { return shape(body, &[]); }
    if let Some(body) = request.get("lookupScripture") {
        return shape(body, &["bible", "reference"]) && short(body, "bible", 16) && short(body, "reference", 160);
    }
    if let Some(body) = request.get("searchScripture") {
        return shape(body, &["bible", "query", "limit"]) && short(body, "bible", 16) && short(body, "query", 160)
            && matches!(body["limit"].as_u64(), Some(1..=30));
    }
    if let Some(body) = request.get("makeScripture") {
        return shape(body, &["bible", "reference", "library", "verseNumbers", "translationInReference", "fitOutputs", "preview", "slideParts"])
            && short(body, "bible", 16) && short(body, "reference", 160)
            && body["library"] == "Ayat" && body["fitOutputs"] == true && body["preview"].is_boolean()
            && body["verseNumbers"].is_boolean() && body["translationInReference"] == true
            && matches!(body["slideParts"].as_u64(), Some(0 | 2 | 3));
    }
    if let Some(body) = request.get("searchLibrary") {
        return shape(body, &["query", "limit"]) && short(body, "query", 160)
            && matches!(body["limit"].as_u64(), Some(1..=80));
    }
    if let Some(body) = request.get("checkRundownFiles") {
        return shape(body, &["playlistId", "background"]) && short(body, "playlistId", 96) && body["background"] == true;
    }
    if let Some(edit) = request.get("editRundown") {
        if let Some(delete) = edit.get("delete") {
            return shape(edit, &["id", "baseRevision", "delete"]) && shape(delete, &[]) && short(edit, "id", 96)
                && edit["baseRevision"].as_str().and_then(|v| v.parse::<u64>().ok()).is_some_and(|v| v > 0);
        }
        return edit.as_object().is_some_and(|e| {
            e.keys().all(|k| matches!(k.as_str(), "id" | "baseRevision" | "replace" | "create")) &&
                (edit.get("replace").is_some() ^ edit.get("create").is_some())
        });
    }
    if let Some(edit) = request.get("editTemplate") {
        return edit.as_object().is_some_and(|e| e.contains_key("replace") &&
            e.keys().all(|k| matches!(k.as_str(), "id" | "baseRevision" | "replace")));
    }
    if let Some(edit) = request.get("editPresentation") {
        let Some(ops) = edit.get("ops").and_then(|o| o.as_array()).filter(|o| o.len() == 1) else { return false; };
        let Some(doc) = ops[0].get("replace") else { return false; };
        return edit.as_object().is_some_and(|e| e.keys().all(|k| matches!(k.as_str(), "id" | "baseRevision" | "ops" | "deletedSlideIds")))
            && edit.get("deletedSlideIds").is_none_or(|v| v.as_array().is_some_and(|ids|
                ids.iter().all(|id| id.as_str().is_some_and(|s| !s.trim().is_empty() && s.len() <= 96))))
            && edit.get("baseRevision").is_some_and(|v| v.as_u64().is_some() || v.as_str().is_some_and(|s| s.parse::<u64>().is_ok()))
            && matches!(doc.get("library").and_then(|v| v.as_str()), Some("Song" | "SING"))
            && doc.get("groups").and_then(|g| g.as_array()).is_some_and(|groups| groups.iter().all(|group|
                group.get("slides").and_then(|s| s.as_array()).is_some_and(|slides| slides.iter().all(|slide|
                    slide.get("actions").and_then(|a| a.as_array()).is_none_or(Vec::is_empty) &&
                    slide.get("elements").and_then(|e| e.as_array()).is_some_and(|elements| elements.iter().all(|element|
                        element.as_object().is_some_and(|e| e.len() == 1 && e.contains_key("text"))))))));
    }
    request.contains_key("getPresentation") || request.contains_key("listPresentations") ||
        request.contains_key("proposeSong") || request.contains_key("checkLyrics") ||
        request.contains_key("fitSavedLyrics") && request.get("fitSavedLyrics").is_some_and(|r| r.get("draft").is_some() && r.get("splits").is_none() && r.get("presentationId").is_none())
}

fn refused(id: u64, message: &str) -> Vec<u8> { error(id, pb::ErrorCode::Unauthorized, message) }

fn error(id: u64, code: pb::ErrorCode, message: &str) -> Vec<u8> {
    answer(id, pb::response::Result::Error(api::library::error(code, message)))
}

fn done(id: u64) -> Vec<u8> { answer(id, pb::response::Result::Done(pb::Done::default())) }

fn answer(id: u64, result: pb::response::Result) -> Vec<u8> {
    pb::ServerMessage { msg: Some(pb::server_message::Msg::Response(pb::Response { id, result: Some(result) })) }.encode_to_vec()
}

#[cfg(test)]
mod tests {
    use super::{WebPreviews, pb, plan_changed, plan_request};

    #[tokio::test(flavor = "current_thread")]
    async fn clean_exit_sends_the_booth_close_frame_on_the_authenticated_socket() {
        use super::{Duration, Message, SinkExt, StreamExt};
        let path = std::env::temp_dir().join(format!("mp-exit-{}.json", api::new_token()));
        let access = super::Access::load(path.clone()).unwrap();
        access.set_live_rundown(Some("sunday"));
        let (stop, mut shutdown) = tokio::sync::mpsc::channel(1);
        access.shutdown.set(stop).unwrap();
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("ws://{}", listener.local_addr().unwrap()).parse().unwrap();
        let peer = async {
            let stream = listener.accept().await.unwrap().0;
            let mut ws = tokio_tungstenite::accept_async(stream).await.unwrap();
            let first = ws.next().await.unwrap().unwrap();
            assert_eq!(serde_json::from_str::<serde_json::Value>(first.to_text().unwrap()).unwrap()["liveRundown"], "sunday");
            ws.send(Message::text(r#"{"event":"state","entries":[]}"#)).await.unwrap();
            while !access.gateway.read().unwrap().connected { tokio::task::yield_now().await; }
            let booth = access.clone();
            let quit = tokio::task::spawn_blocking(move || booth.shutdown());
            // A stationary video cue can already be in flight on connect.
            let frame = loop {
                match ws.next().await.unwrap().unwrap() {
                    Message::Close(Some(frame)) => break frame,
                    Message::Text(_) => continue,
                    _ => panic!("missing close"),
                }
            };
            assert_eq!(u16::from(frame.code), 1000);
            assert_eq!(frame.reason.as_str(), "booth shutdown");
            ws.flush().await.unwrap();
            quit.await.unwrap();
        };
        let client = super::connect_gateway(&url, "", access.profile.subscribe(), access.endpoint.subscribe(),
            access.gateway.clone(), &path, Default::default(), access.browser_operating.clone(),
            access.live_rundown.subscribe(), access.speaker_video.subscribe(), access.service.subscribe(),
            &access.edits, &mut shutdown);
        let ((), result) = tokio::time::timeout(Duration::from_secs(4), async {
            tokio::join!(peer, client)
        }).await.unwrap();
        assert!(result.is_some() && shutdown.is_closed());
        std::fs::remove_file(path).unwrap();
    }

    /// A public copy of the app waits at our gateway without a myPlan account. Its files stay on its computer.
    #[tokio::test(flavor = "current_thread")]
    async fn files_leave_the_computer_only_after_a_pic_paired_the_booth() {
        use super::{Duration, Message, SinkExt};
        let path = std::env::temp_dir().join(format!("mp-paired-{}.json", api::new_token()));
        let access = super::Access::load(path.clone()).unwrap();
        access.profile.send_modify(|p| p.enabled = true);
        let (wake, woken) = std::sync::mpsc::sync_channel(1);
        access.edits.wake.set(wake).unwrap();
        let (_stop, mut shutdown) = tokio::sync::mpsc::channel(1);
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let url = format!("ws://{}", listener.local_addr().unwrap()).parse().unwrap();
        let peer = async {
            let stream = listener.accept().await.unwrap().0;
            let mut ws = tokio_tungstenite::accept_async(stream).await.unwrap();
            ws.send(Message::text(r#"{"event":"state","entries":[]}"#)).await.unwrap();
            while !access.gateway.read().unwrap().connected { tokio::task::yield_now().await; }
            assert!(!access.gateway.read().unwrap().serves("plan-files"));
            assert!(access.gateway.read().unwrap().serves("canva-preview"));
            assert!(woken.try_recv().is_err());
            ws.send(Message::text(r#"{"event":"state","entries":[],"planNotifications":true}"#)).await.unwrap();
            while !access.gateway.read().unwrap().paired { tokio::task::yield_now().await; }
            assert!(access.gateway.read().unwrap().serves("plan-files"));
            // An edit saved before the pairing goes out now.
            woken.try_recv().unwrap();
        };
        let client = super::connect_gateway(&url, "", access.profile.subscribe(), access.endpoint.subscribe(),
            access.gateway.clone(), &path, Default::default(), access.browser_operating.clone(),
            access.live_rundown.subscribe(), access.speaker_video.subscribe(), access.service.subscribe(),
            &access.edits, &mut shutdown);
        tokio::time::timeout(Duration::from_secs(4), async {
            tokio::select! { () = peer => {}, _ = client => panic!("the gateway connection ended") }
        }).await.unwrap();
        let _ = std::fs::remove_file(path);
    }

    #[test]
    fn the_gateway_events_for_the_speakers_laptop_parse() {
        // The same JSON the gateway's laptop.py sends (gateway/test_laptop.py).
        let code = serde_json::from_str(r#"{"event":"laptop_code","code":"4821"}"#);
        assert!(matches!(code, Ok(super::GatewayEvent::LaptopCode { code, .. }) if code == "4821"));
        let offer = serde_json::from_str(r#"{"event":"laptop_offer","id":"a1","sdp":"v=0\r\n"}"#);
        assert!(matches!(offer, Ok(super::GatewayEvent::LaptopOffer { id, sdp, laptop, turn: None }) if id == "a1" && sdp == "v=0\r\n" && laptop.is_empty()));
        let relayed = serde_json::from_str(r#"{"event":"laptop_offer","id":"a2","sdp":"v=0\r\n","laptop":"p1",
            "turn":{"urls":["turn:203.0.113.7:3478"]}}"#);
        assert!(matches!(relayed, Ok(super::GatewayEvent::LaptopOffer { laptop, turn: Some(turn), .. })
            if laptop == "p1" && turn.urls == ["turn:203.0.113.7:3478"]));
    }

    #[test]
    fn the_offer_of_a_short_path_parses_and_this_booth_says_that_it_knows_it() {
        // The same JSON the gateway's direct.py sends (gateway/test_direct.py).
        let offer = serde_json::from_str(r#"{"event":"direct_offer","id":"a1","session":"s1","sdp":"v=0\r\n","near":true,
            "turn":{"urls":["turn:203.0.113.7:3478"]}}"#);
        assert!(matches!(offer, Ok(super::GatewayEvent::DirectOffer { id, session, sdp, near: true, turn: Some(_) })
            if id == "a1" && session == "s1" && sdp == "v=0\r\n"));
        let profile = super::profile_message(&super::Profile {
            enabled: true, name: String::new(), access_id: String::new(), passcode: String::new(), token: String::new(),
            browser_control: true, shared_decks: Default::default(), control_epoch: 0, frame_rate: Default::default(),
        }, None).unwrap().into_text().unwrap();
        assert!(profile.contains(r#""direct""#), "without it the gateway sends no offer");
    }

    #[test]
    fn the_speakers_pages_can_have_an_address_of_their_own() {
        let page = |origin: &str| super::speaker_pages(origin).map(|url| url.join("/laptop").unwrap().to_string());
        assert_eq!(page("https://remote.mypresenter.app").as_deref(), Some("https://remote.mypresenter.app/laptop"));
        assert_eq!(page("http://127.0.0.1:8074").as_deref(), Some("http://127.0.0.1:8074/laptop"));
        for bad in ["http://remote.mypresenter.app", "https://a:b@127.0.0.1:8074", "javascript:alert(1)", ""] {
            assert_eq!(page(bad), None, "{bad}");
        }
    }

    #[test]
    fn only_the_installed_profile_gets_the_public_gateway() {
        let path = crate::settings::data_dir().join("settings.access.json");
        let feed = Some("https://mypresenter.app/download/");
        assert_eq!(super::installed_gateway(feed, &path).unwrap().as_str(), "wss://access.mypresenter.app/");
        assert!(super::installed_gateway(None, &path).is_none());
        assert!(super::installed_gateway(Some("https://mypresenter.app/updates/test/"), &path).is_none());
        assert!(super::installed_gateway(feed, &path.with_file_name("test.access.json")).is_none());
    }

    #[test]
    fn a_new_passcode_keeps_the_machine_identity_and_nobody_else_can_choose_it() {
        use api::BoothAccess;
        let path = std::env::temp_dir().join(format!("mp-access-{}.json", api::new_token()));
        let access = super::Access::load(path.clone()).unwrap();
        let mut profile = access.profile.borrow().clone();
        assert_eq!(profile.access_id.len(), 20);
        assert_eq!(profile.token.len(), 60);
        assert_eq!(profile.passcode.len(), 4);
        assert!(profile.passcode.bytes().all(|c| c.is_ascii_digit()));
        assert!(access.status().access_id.is_empty());
        access.gateway.write().unwrap().access_id = Some("B3CH7K".into());
        assert_eq!(access.status().passcode, profile.passcode);
        let old = "12345678";
        profile.passcode = old.into();
        access.replace_profile(profile.clone());
        let pin = access.status().passcode;
        assert_eq!(pin.len(), 4);
        assert!(access.update(pb::SetBoothAccess { passcode: Some("0000".into()), ..Default::default() }).is_err());
        access.update(pb::SetBoothAccess { name: Some("Renamed".into()), ..Default::default() }).unwrap();
        let reopened = super::Access::load(path.clone()).unwrap();
        let saved = reopened.profile.borrow();
        assert_eq!((saved.token.as_str(), saved.access_id.as_str()), (profile.token.as_str(), profile.access_id.as_str()));
        assert_eq!(saved.passcode, old);
        assert_eq!(saved.pairing_code(), pin);
        drop(saved);
        let new = || pb::SetBoothAccess { new_passcode: true, ..Default::default() };
        assert!(reopened.update(pb::SetBoothAccess { name: Some("Other".into()), ..new() }).is_err());
        reopened.update(pb::SetBoothAccess { enabled: Some(false), ..Default::default() }).unwrap();
        assert!(reopened.update(new()).is_err());
        reopened.update(pb::SetBoothAccess { enabled: Some(true), ..Default::default() }).unwrap();
        {
            let mut gateway = reopened.gateway.write().unwrap();
            gateway.access_id = Some("B3CH7K".into());
            gateway.plan = super::speaker_pages("https://plan.example.org");
        }
        let mut before = pin;
        for _ in 0..20 {
            let now = reopened.update(new()).unwrap();
            assert_eq!(now.passcode.len(), 4);
            assert_ne!(now.passcode, before);
            assert_eq!(now.plan_link, format!("https://plan.example.org/#booth=B3CH7K&code={}", now.passcode));
            before = now.passcode;
        }
        let again = super::Access::load(path.clone()).unwrap();
        let kept = again.profile.borrow();
        assert_eq!((kept.token.as_str(), kept.access_id.as_str(), kept.passcode.as_str()),
            (profile.token.as_str(), profile.access_id.as_str(), before.as_str()));
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn gateway_receives_the_live_rate_even_if_a_profile_save_overlaps() {
        let path = std::env::temp_dir().join(format!("mp-clock-{}.json", api::new_token()));
        let access = super::Access::load(path.clone()).unwrap();
        let saved = access.profile.borrow().clone();
        for rate in crate::rate::FrameRate::ALL {
            access.set_frame_rate(rate);
            access.replace_profile(saved.clone());
            access.set_live_rundown(Some("sunday"));
            let msg = super::profile_message(&access.profile.borrow(), access.live_rundown.borrow().as_deref()).unwrap();
            let json: serde_json::Value = serde_json::from_str(msg.to_text().unwrap()).unwrap();
            assert_eq!(json["frameRate"], rate.to_string());
            assert_eq!(json["liveRundown"], "sunday");
        }
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn identical_video_cues_in_two_services_reach_the_right_speaker() {
        use crate::show::{Show, SpeakerVideo};
        let path = std::env::temp_dir().join(format!("mp-video-{}.json", api::new_token()));
        let access = super::Access::load(path.clone()).unwrap();
        let mut show = Show::new(&Default::default(), Default::default(), 1);
        show.speaker_video = Some(SpeakerVideo {
            root: "talk".into(), item: "clip".into(), duration: Some(72), playing: false,
        });
        let mut video = access.speaker_video.subscribe();
        let mut live = access.live_rundown.subscribe();
        let encode = |cue: &Option<serde_json::Value>| cue.as_ref().unwrap().to_string();
        for id in ["morning", "evening"] {
            let t = pb::Telemetry {
                segment: Some(pb::SegmentState { rundown_id: id.into(), ..Default::default() }),
                ..Default::default()
            };
            access.set_live_rundown(Some(id));
            access.set_speaker_video(&show, &t);
            assert!(video.has_changed().unwrap(), "missing cue for {id}");
            assert!(super::after_profile(&live, &mut video, encode).is_none());
            assert_eq!(live.borrow_and_update().as_deref(), Some(id));
            let body = super::after_profile(&live, &mut video, encode).unwrap();
            let frame: serde_json::Value = serde_json::from_str(&body).unwrap();
            assert_eq!(frame["document"], id);
            assert_eq!(frame["video"]["item"], "clip");
            access.set_speaker_video(&show, &t);
            assert!(!video.has_changed().unwrap());
        }
        show.speaker_video = None;
        access.set_speaker_video(&show, &pb::Telemetry::default());
        assert!(video.borrow().is_none());
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn service_timing_only_uses_the_confirmed_live_card_and_has_a_frame_budget() {
        let path = std::env::temp_dir().join(format!("mp-service-{}.json", api::new_token()));
        let access = super::Access::load(path.clone()).unwrap();
        let mut t = pb::Telemetry {
            booth_second: Some(36000), time: 12., rundown: Some("r".into()),
            progress: Some(pb::RundownProgress {run: 2, item_id: "a".into(), done: vec!["intro".into()], ..Default::default()}),
            segment: Some(pb::SegmentState { rundown_id: "r".into(), segment_id: "s".into(),
                item_id: "a".into(), item_started: 9., ..Default::default() }),
            cue_preview: Some(pb::CuePreview { position: 55, revision: 7, ..Default::default() }),
            stage_timer: Some(pb::StageTimerState {remaining: 44.7, running: true, ..Default::default()}),
            video_start: Some(10.), video_end: Some(17.2),
            ..Default::default()
        };
        access.service_clock(&t);
        let mut updates = access.service.subscribe();
        let value = updates.borrow().as_ref().unwrap().2.clone();
        assert_eq!(value["stage"], 45);
        assert_eq!(value["videoRemaining"], 6);
        assert_eq!(value["elapsed"], 3);
        assert_eq!(value["revision"], "7");
        assert_eq!(value["run"], 2);
        assert_eq!(value["done"][0], "intro");
        t.time += 0.1;
        access.service_clock(&t);
        assert!(!updates.has_changed().unwrap());
        // A long service can exceed the control frame budget before any
        // card is skipped. Absence used to mean that nobody had a turn.
        for size in [645, 700] {
            t.cue_preview.as_mut().unwrap().position += 1;
            t.progress.as_mut().unwrap().done = vec!["played".repeat(size)];
            access.service_clock(&t);
            let value = updates.borrow_and_update().as_ref().unwrap().2.clone();
            assert!(value.to_string().len() <= 4096);
            assert!(value["skipped"].is_array());
            assert_eq!(value.get("done"), Some(&serde_json::Value::Null));
        }
        t.cue_preview.as_mut().unwrap().position += 1;
        t.media_failed = true;
        t.progress.as_mut().unwrap().done = vec!["played".repeat(700)];
        t.progress.as_mut().unwrap().skipped = vec!["omitted".repeat(630)];
        access.service_clock(&t);
        assert!(updates.has_changed().unwrap());
        assert!(updates.borrow().as_ref().unwrap().2.get("videoRemaining").is_none());
        assert!(updates.borrow().as_ref().unwrap().2.get("done").is_none());
        assert!(updates.borrow_and_update().as_ref().unwrap().2["skipped"].is_null());
        t.progress.as_mut().unwrap().item_id = "another".into();
        access.service_clock(&t);
        assert!(updates.borrow().is_none());
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn web_monitor_rates_stay_bounded_and_respect_a_slower_link() {
        for (requested, cap) in [(30., 8.), (0., 8.), (f32::NAN, 8.), (4., 4.), (0.1, 1.)] {
            let mut web = WebPreviews::default();
            let mut set = pb::SetPreviews { previews: vec![pb::PreviewRequest {
                screen_id: "A".into(), width: 640, height: 360, max_fps: requested,
                ..Default::default()
            }] };
            assert!(web.ask(9, &mut set));
            let p = &set.previews[0];
            assert_eq!((p.width, p.height, p.max_fps), (416, 256, cap));
        }
    }

    #[test]
    fn the_web_sees_three_screens_and_the_laptop_card_but_cannot_send_a_command() {
        use pb::live_command::Cmd;
        let view = |next: Option<Cmd>| pb::PreviewRequest { scene: 0,
            screen_id: "A".into(), width: 480, height: 270, max_fps: 15.,
            next: next.map(|cmd| pb::LiveCommand { cmd: Some(cmd), ..Default::default() }).into_iter().collect(),
        };
        let asks = |last, more: usize| WebPreviews::default().ask(9, &mut pb::SetPreviews {
            previews: (0..3 + more).map(|_| view(None)).chain([view(Some(last))]).collect(),
        });
        assert!(asks(Cmd::GoItem(4), 0), "the laptop card");
        assert!(asks(Cmd::GoItemId("laptop".into()), 0), "the laptop card of a rundown a PIC edits");
        assert!(!asks(Cmd::Clear(0), 0), "a preview only looks ahead");
        assert!(!asks(Cmd::GoItem(4), 1), "four at most");
    }

    #[test]
    fn preparation_allows_only_bounded_search_and_scripture_creation() {
        use serde_json::json;
        let allowed = |key: &str, args| plan_request(&json!({"request":{"id":"1",key:args}}));
        let mut removal = json!({"id":"song","baseRevision":"1","deletedSlideIds":["b"],
            "ops":[{"replace":{"library":"Song","groups":[{"slides":[{"id":"a","elements":[{"text":{"text":"A"}}]}]}]}}]});
        assert!(allowed("editPresentation", removal.clone()));
        removal["deletedSlideIds"] = json!([{"id":"b"}]);
        assert!(!allowed("editPresentation", removal));
        let mut delete = json!({"id":"day","baseRevision":"3","delete":{}});
        assert!(allowed("editRundown", delete.clone()));
        assert!(!allowed("editTemplate", delete.clone()));
        delete["baseRevision"] = json!("0");
        assert!(!allowed("editRundown", delete.clone()));
        delete["baseRevision"] = json!("3");
        delete["replace"] = json!({"id":"day"});
        assert!(!allowed("editRundown", delete));
        assert!(allowed("listBibles", json!({})));
        assert!(allowed("listMedia", json!({})));
        assert!(!allowed("listMedia", json!({"path":"c:/private"})));
        let mut images = json!({"card":{"documentId":"day","itemId":"card"},"imageTitle":"Message",
            "imageSlides":[{"id":"a".repeat(32),"version":"b".repeat(32)}]});
        assert!(allowed("importPlanAttachment", images.clone()));
        images["imageSlides"][0]["path"] = json!("c:/private");
        assert!(!allowed("importPlanAttachment", images));
        let mut file = json!({"card":{"documentId":"day","itemId":"card"},
            "attachmentId":"a".repeat(32),"version":"b".repeat(32)});
        assert!(allowed("importPlanAttachment", file.clone()));
        file["version"] = json!("");
        assert!(!allowed("importPlanAttachment", file));
        assert!(allowed("searchScripture", json!({"bible":"TB","query":"kasih","limit":20})));
        assert!(allowed("lookupScripture", json!({"bible":"TB","reference":"Yoh 3:16"})));
        assert!(allowed("searchLibrary", json!({"query":"chorus","limit":40})));
        assert!(!allowed("searchLibrary", json!({"query":"test","limit":999999})));
        assert!(allowed("checkRundownFiles", json!({"playlistId":"sunday","background":true})));
        let mut passage = json!({"bible":"TB","reference":"Yoh 3:16","library":"Ayat","verseNumbers":true,
            "translationInReference":true,"fitOutputs":true,"preview":false,"slideParts":0});
        assert!(allowed("makeScripture", passage.clone()));
        passage["library"] = json!("Song");
        assert!(!allowed("makeScripture", passage));
        for key in ["live", "editLook", "setSettings", "importDeck", "importPlanAttachment"] {
            assert!(!allowed(key, json!({})));
        }
    }

    #[test]
    fn preparation_observer_ignores_live_and_initial_state() {
        for kind in ["rundownChanged", "templateChanged", "presentationChanged", "presentationRemoved", "mediaShelfChanged"] {
            let event = format!(r#"{{"event":{{"seq":"1","{kind}":{{"id":"test"}}}}}}"#);
            assert!(plan_changed(&event), "missing {kind}");
        }
        for frame in [
            r#"{"event":{"live":{"slideChanged":{"index":2}}}}"#,
            r#"{"snapshot":{"seq":"1","rundowns":[]}}"#,
            r#"{"telemetry":{"playlist":"service"}}"#,
            r#"{"event":{"health":{"score":98}}}"#,
            r#"{"event":{"displayConfigurationChanged":{}}}"#,
        ] {
            assert!(!plan_changed(frame), "forwarded {frame}");
        }
    }

    #[test]
    fn a_command_that_waited_in_a_dead_line_is_not_played() {
        use std::time::{Duration, Instant};
        let (mut beats, start) = (super::Beats::default(), Instant::now());
        for i in 1..=40 { beats.heard(i, start + Duration::from_secs(i)); }
        let at = |seconds| start + Duration::from_secs(seconds);
        assert!(beats.in_time(39, at(41)));
        assert!(!beats.in_time(39, at(45)), "the line stood still after this beat");
        assert!(!beats.in_time(3, at(41)) && !beats.in_time(99, at(41)), "forgotten and unknown beats prove nothing");
        assert!(beats.in_time(0, at(45)), "an older browser program names none");
    }

    #[tokio::test]
    async fn a_relay_that_stands_still_holds_up_no_command() {
        let dead = futures_util::sink::unfold((), |(), _: super::Message| std::future::pending::<Result<(), ()>>());
        let mut browser = super::ToBrowser::new(Box::pin(dead));
        assert!(browser.room(0));
        for _ in 0..3 { browser.send(super::Message::Binary(vec![1; 100].into())).unwrap(); }
        assert!(!browser.room(super::ANSWERS), "without a short path the booth's news waits, and stays the latest");
        browser.writer.abort_all();
        assert!(browser.written().await.is_none(), "the end of the line ends the relay");
    }
}
