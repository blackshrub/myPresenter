//! System health: myPresenter, vMix and OBS must agree (frame rate, size, NDI sources, encoder,
//! bitrate, sound, colour, receivers, alpha, the network link). A thread of its own at normal priority,
//! never the frame thread: every POLL it reads what the core shares, vMix's web API, OBS through
//! obs-websocket 5 and this computer's link, runs the checks and publishes a HealthReport when it
//! changed. The score is 100 minus the weights of the open findings; any critical one makes it red.
//!
//! A fix runs only for findings the operator approved with a click (ApplyFixes: chosen ones, or
//! every safe one); the finding is checked again at once and marked fixed ("Beres") or explained.
//! Changes that would show on air wait: OBS changes while OBS streams or records, vMix changes while
//! the input is on program or in an overlay. Each fix is logged (health.log); those whose earlier
//! value could be read can be undone.
//!
//! Never: OBS's GetStreamServiceSettings (it returns the stream key), and starting or stopping OBS's
//! stream or recording. The OBS client refuses every request outside READS and WRITES.

use api::pb::{self, FixKind, FixState, HealthCheck as Check, StudioApp as App};
use engine::model::{Look, Screen};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashMap, VecDeque};
use std::net::{Ipv4Addr, TcpStream, ToSocketAddrs, UdpSocket};
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::{Arc, Mutex, mpsc};
use std::time::{Duration, Instant};

#[cfg(any(windows, test))]
mod profile;
mod signals;
pub(crate) mod pattern;
pub use signals::Trace;

pub const POLL: Duration = Duration::from_secs(5);
/// OBS's profile and NDI sources change rarely: read every SLOW-th poll (and on every check asked for).
const SLOW: u64 = 6;
const TIMEOUT: Duration = Duration::from_secs(2);

/// Every OBS request a check may send.
pub const READS: &[&str] = &[
    "GetVersion",
    "GetStats",
    "GetVideoSettings",
    "GetStreamStatus",
    "GetCurrentProgramScene",
    "GetRecordStatus",
    "GetProfileParameter",
    "GetInputList",
    "GetInputSettings",
    "GetSourceActive",
    "GetSceneItemList",
    "GetGroupSceneItemList",
    "GetInputMute",
    "GetInputVolume",
    "GetSourceFilterList",
    "GetSourceScreenshot",
];
/// The only OBS requests that change anything, sent only for approved fixes.
pub const WRITES: &[&str] = &[
    "SetVideoSettings",
    "SetProfileParameter",
    "SetInputSettings",
];

/// The OBS profile parameters the checks read: (category, name).
const PARAMS: &[(&str, &str)] = &[
    ("Output", "Mode"),
    ("SimpleOutput", "StreamEncoder"),
    ("SimpleOutput", "VBitrate"),
    ("AdvOut", "Encoder"),
    ("Audio", "SampleRate"),
    ("Video", "ColorFormat"),
    ("Video", "ColorSpace"),
    ("Video", "ColorRange"),
];

/// DistroAV's NDI source settings and their defaults (absent from GetInputSettings when unchanged).
const NDI_DEFAULTS: &[(&str, i64)] = &[
    ("ndi_bw_mode", 0),    // Highest
    ("ndi_sync", 2),       // Source Timing
    ("latency", 0),        // Normal (safe)
    ("yuv_range", 1),      // Limited
    ("yuv_colorspace", 2), // BT.709
];

/// What to check besides myPresenter, from settings.json (studio) and the OBS password.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Config {
    /// OBS's computer and obs-websocket port; None: OBS is not checked.
    pub obs: Option<(String, u16)>,
    pub obs_password: Option<String>,
    /// vMix's web API ("http://127.0.0.1:8088/api"); None: vMix is not checked.
    pub vmix: Option<String>,
    /// settings.audio.output: the device whose sample rate counts.
    pub audio_output: String,
    /// vMix's own settings file (its master format): found on this computer when vMix is set up.
    pub vmix_settings: Option<std::path::PathBuf>,
}

impl Config {
    pub fn new(s: &crate::settings::Settings) -> Config {
        let host = s.studio.obs.host.trim();
        let url = s.studio.vmix.url.trim();
        Config {
            obs: (!host.is_empty()).then(|| (host.to_owned(), s.studio.obs.port)),
            obs_password: crate::secrets::obs_password(),
            vmix: (!url.is_empty()).then(|| url.trim_end_matches('/').to_owned()),
            audio_output: s.audio.output.clone(),
            vmix_settings: if url.is_empty() {
                None
            } else {
                vmix_settings_file()
            },
        }
    }
}

/// myPresenter's side; the core sends it again when it changes (Msg::Own).
#[derive(Clone, Debug, Default)]
pub struct Own {
    /// The master clock's rate (30000, 1001).
    pub rate: (u32, u32),
    /// This computer's name, which NDI puts before our source names.
    pub host: String,
    pub screens: Vec<Screen>,
    pub looks: Vec<Look>,
    pub library: LibraryStart,
}

/// What happened to the library when this run started.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct LibraryStart {
    /// The backup of this UNIX time replaced a damaged library.
    pub restored: Option<u64>,
    /// The backup folder could not be written: a missing drive, no rights, a full disk.
    pub backup_failed: bool,
}

/// NDI receivers per screen, written by the frame thread twice a second.
pub type Outputs = Arc<Mutex<Vec<pb::OutputState>>>;

/// This computer's name as NDI shows it.
pub fn host_name() -> String {
    #[cfg(windows)]
    let name = std::env::var("COMPUTERNAME").unwrap_or_default();
    #[cfg(unix)]
    let name = {
        let mut buf = [0_u8; 256];
        // SAFETY: gethostname writes at most buf.len() bytes and can omit the terminator.
        if unsafe { libc::gethostname(buf.as_mut_ptr().cast(), buf.len()) } != 0 {
            return String::new();
        }
        String::from_utf8_lossy(buf.split(|&b| b == 0).next().unwrap_or_default()).into_owned()
    };
    name.trim().to_uppercase()
}

// ---------------------------------------------------------------- what is read

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Vmix {
    pub observed: u64,
    pub version: String,
    pub streaming: Option<bool>,
    pub recording: Option<bool>,
    pub inputs: Vec<VmixInput>,
    /// The input on program, and those in overlays now.
    pub active: u32,
    pub overlays: Vec<u32>,
}

/// vMix's master format (Settings: frame rate, output size, audio sample rate).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct VmixFormat {
    pub rate: (u32, u32),
    pub size: (u32, u32),
    pub sample_rate: u32,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct VmixInput {
    pub key: String,
    pub number: u32,
    pub kind: String,
    pub title: String,
    /// A vMix composition refers to its layers by input key, not by number.
    pub layers: Vec<String>,
    pub muted: Option<bool>,
    pub audio: Option<bool>,
}

impl Vmix {
    /// The NDI input can be visible through several nested compositions.
    /// Walk by key so moving a tile cannot bypass the on-air interlock.
    fn on_air(&self, key: &str) -> bool {
        let mut pending: Vec<_> = self
            .inputs
            .iter()
            .filter(|i| i.number == self.active || self.overlays.contains(&i.number))
            .collect();
        let mut seen = std::collections::HashSet::new();
        while let Some(i) = pending.pop() {
            if i.key == key {
                return true;
            }
            if seen.insert(i.key.as_str()) {
                pending.extend(
                    self.inputs
                        .iter()
                        .filter(|child| i.layers.contains(&child.key)),
                );
            }
        }
        false
    }
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Obs {
    pub paths: BTreeMap<String, Trace>,
    pub observed: u64,
    pub version: String,
    pub websocket: String,
    pub fps: (u32, u32),
    pub base: (u32, u32),
    pub output: (u32, u32),
    pub streaming: bool,
    pub recording: bool,
    pub paused: bool,
    pub reconnecting: bool,
    pub program: String,
    pub stream: StreamSample,
    /// Cumulative (skipped, total) frames on the render thread, even off stream.
    pub render: Option<(u64, u64)>,
    /// OBS's CPU use, percent.
    pub cpu: f64,
    /// "Category.Name" -> value (the default when unset).
    pub params: BTreeMap<String, String>,
    pub ndi: Vec<NdiSource>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct StreamSample {
    pub skipped: u64,
    pub total: u64,
    pub bytes: u64,
    pub congestion: f64,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct NdiSource {
    pub name: String,
    /// As stored: settings left at their defaults are absent (NDI_DEFAULTS).
    pub settings: Value,
    /// Shown on program or preview now (DistroAV disconnects hidden sources by default).
    pub active: bool,
}

impl NdiSource {
    fn source(&self) -> &str {
        self.settings["ndi_source_name"].as_str().unwrap_or("")
    }
    fn int(&self, key: &str) -> i64 {
        self.settings[key]
            .as_i64()
            .unwrap_or_else(|| default_of(key))
    }

    fn change(&self, to: Value) -> ObsInputChange {
        ObsInputChange {
            input: self.name.clone(),
            source: self.source().to_owned(),
            from: input_values(&self.settings, &to),
            to,
        }
    }

    // DistroAV's Lowest mode intentionally skips the OBS video buffer.
    // A picture-only LED input has no audio track to synchronise with it.
    fn unbuffered_video_only(&self) -> bool {
        self.int("latency") == 2 && self.settings["ndi_audio"] == false
    }
}

fn default_of(key: &str) -> i64 {
    NDI_DEFAULTS.iter().find(|d| d.0 == key).map_or(0, |d| d.1)
}

/// Compare just the options this change touches. OBS omits defaults.
fn input_values(settings: &Value, keys: &Value) -> Value {
    let mut values = json!({});
    for key in keys.as_object().expect("input settings").keys() {
        values[key] = settings.get(key).cloned().unwrap_or_else(|| json!(default_of(key)));
    }
    values
}

#[derive(Clone, Debug, PartialEq)]
pub struct ObsInputChange {
    input: String,
    source: String,
    from: Value,
    to: Value,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Link {
    pub name: String,
    /// None: the adapter does not say (virtual adapters).
    pub mbps: Option<u64>,
}

/// One round of reading; the checks are a pure function of it.
#[derive(Clone, Debug, Default)]
pub struct Scan {
    pub own: Own,
    pub receivers: Vec<pb::OutputState>,
    pub booth: Option<pb::BoothHealth>,
    /// The sample rate Windows runs our audio device at; None: no device.
    pub device: Option<(String, u32)>,
    /// None: not set up.
    pub vmix: Option<Result<Vmix, String>>,
    /// vMix's master format, from its settings file on this computer (its API does not report it).
    pub vmix_format: Option<VmixFormat>,
    pub obs: Option<Result<Obs, String>>,
    /// Selected local profile only, never proof that OBS or a source is live.
    pub saved_obs: Option<Obs>,
    pub link: Option<Link>,
    /// The stream over about the last minute: (seconds, skipped, total, bytes).
    pub stream_window: Option<(f64, u64, u64, u64)>,
    pub render_window: Option<RenderWindow>,
    /// Windows only: whether our firewall rule exists, as the core last checked.
    pub firewall: Option<bool>,
    /// The booth has a code for a guest laptop, which on this network connects straight to the core.
    pub laptop: bool,
    /// Cameras behind the lyrics that a view waits for, without a picture (cameras::silent).
    pub cameras: Vec<String>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct RenderWindow {
    pub seconds: u32,
    pub missed: u32,
    pub frames: u32,
}

/// Keep at most one OBS sample per second across simultaneous rechecks.
/// Restart after a counter reset or a long gap between readings.
#[derive(Default)]
struct RenderHistory(VecDeque<(Instant, u64, u64)>);

impl RenderHistory {
    fn push(&mut self, now: Instant, counters: Option<(u64, u64)>) -> Option<RenderWindow> {
        let Some((missed, frames)) = counters.filter(|(m, f)| m <= f) else {
            self.0.clear();
            return None;
        };
        if let Some(&(then, m, f)) = self.0.back()
            && (now - then > POLL * 3 || missed < m || frames < f || missed - m > frames - f)
        {
            self.0.clear();
        }
        if self.0.back().is_none_or(|(then, ..)| now - *then >= Duration::from_secs(1)) {
            self.0.push_back((now, missed, frames));
        }
        while self.0.front().is_some_and(|(then, ..)| now - *then > Duration::from_secs(60)) {
            self.0.pop_front();
        }
        let &(then, m, f) = self.0.front()?;
        let seconds = (now - then).as_secs() as u32;
        if seconds < 20 || frames == f {
            return None;
        }
        Some(RenderWindow {
            seconds,
            missed: (missed - m).try_into().ok()?,
            frames: (frames - f).try_into().ok()?,
        })
    }
}

// ---------------------------------------------------------------- findings

/// What a fix does. Each run returns its own undo when the earlier value could be read.
#[derive(Clone, Debug, PartialEq)]
pub enum Fix {
    /// SetVideoSettings; OBS takes it only while it sends nothing.
    ObsVideo { from: (u32, u32), to: (u32, u32) },
    /// SetProfileParameter (category, name, reviewed value, new value); `reset` resets OBS's video after them, so
    /// colour settings apply now.
    ObsParams {
        params: Vec<(String, String, String, String)>,
        reset: bool,
    },
    /// SetInputSettings per source (only the given keys change).
    ObsInputs(Vec<ObsInputChange>),
    /// NDISelectSourceByName per vMix input: (key, approved original, target).
    VmixSource(Vec<(String, String, String)>),
    /// Our screens' alpha in settings.json; the core sets the screens up again at once.
    Screens(Vec<(String, ScreenSet)>),
    /// Settings' frame rate ("30", "29.97"): every output and the master clock, from the next frame.
    Rate(String),
    /// Our Windows Firewall rule (system::allow_ndi): Windows asks for an administrator.
    Firewall,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum ScreenSet {
    Alpha(bool),
}

impl Fix {
    /// Applies only when OBS starts again (its sample rate); our own fixes apply at once.
    fn needs_restart(&self) -> bool {
        matches!(self, Fix::ObsParams { params, .. } if params.iter().any(|p| p.0 == "Audio"))
    }
}

#[derive(Clone, Debug)]
pub struct Found {
    pub finding: pb::HealthFinding,
    pub fix: Option<Fix>,
}

#[allow(clippy::too_many_arguments)]
fn found(
    id: String,
    check: Check,
    app: App,
    critical: bool,
    weight: u32,
    subject: &str,
    actual: String,
    expected: String,
    fix: Option<Fix>,
    safe: bool,
) -> Found {
    Found {
        finding: pb::HealthFinding {
            id,
            kind: check.into(),
            app: app.into(),
            critical,
            weight,
            subject: subject.to_owned(),
            actual,
            expected,
            fix: if fix.is_some() {
                FixKind::Automatic
            } else {
                FixKind::Manual
            }
            .into(),
            safe: safe && fix.is_some(),
            ..Default::default()
        },
        fix,
    }
}

/// "29.97", "30", "59.94".
fn fps_text((num, den): (u32, u32)) -> String {
    let f = num as f64 / den.max(1) as f64;
    let s = format!("{f:.2}");
    s.trim_end_matches('0').trim_end_matches('.').to_owned()
}

/// Our NDI source name for a screen ("myPresenter Broadcast"), as core::bin sends it.
fn sender(s: &Screen) -> Option<String> {
    s.output
        .starts_with("ndi:")
        .then(|| format!("myPresenter {}", s.name))
}

/// What receivers see: "HOST (myPresenter Broadcast)".
fn full_name(host: &str, s: &Screen) -> Option<String> {
    sender(s).map(|n| format!("{host} ({n})"))
}

#[derive(Clone, Copy, Debug, PartialEq)]
enum Match {
    /// Our source on this computer.
    Ours,
    /// Our source's name with another computer's (this PC was renamed, or a copy elsewhere).
    Elsewhere,
    /// The ProPresenter output this screen took over (imported as "ndi:<its name>").
    Replaced,
}

/// Which of our screens an NDI name ("HOST (sender)") means.
fn screen_for<'a>(own: &'a Own, ndi: &str) -> Option<(&'a Screen, Match)> {
    let (host, rest) = ndi.split_once(" (")?;
    let name = rest.strip_suffix(')')?;
    let here = host.eq_ignore_ascii_case(&own.host);
    own.screens.iter().find_map(|s| {
        if sender(s).as_deref() == Some(name) {
            return Some((s, if here { Match::Ours } else { Match::Elsewhere }));
        }
        // ProPresenter names its outputs "<host> - <name>"; the import kept one form or the other
        let theirs = s.output.strip_prefix("ndi:")?;
        let short = theirs.rsplit(" - ").next().unwrap_or(theirs);
        (here && (name == theirs || name == short || name.ends_with(&format!(" - {short}"))))
            .then_some((s, Match::Replaced))
    })
}

/// YouTube's minimum and recommended rates by stream encoder, height and frame rate.
/// support.google.com/youtube/answer/2853702 ("Choose live encoder settings, bitrates, and resolutions").
fn youtube_kbps(height: u32, fps: f64, encoder: &str) -> (u32, u32) {
    let (h264, av1_hevc) = match (height, fps > 31.0) {
        (2160.., true) => ((14_000, 50_000), (10_000, 35_000)),
        (2160.., false) => ((11_000, 42_000), (8_000, 30_000)),
        (1440.., true) => ((8_000, 34_000), (6_000, 24_000)),
        (1440.., false) => ((7_000, 21_000), (5_000, 20_000)),
        (1080.., true) => ((6_000, 17_000), (4_000, 12_000)),
        (1080.., false) => ((5_000, 14_000), (4_000, 10_000)),
        (720.., _) => ((3_000, 8_000), (2_000, 6_000)),
        _ => ((400, 4_000), (300, 3_000)),
    };
    // Keep the previous H.264 estimate if OBS omitted the encoder.
    let encoder = encoder.to_ascii_lowercase();
    if ["av1", "hevc", "h265", "h.265", "x265"]
        .iter()
        .any(|id| encoder.contains(id))
    {
        av1_hevc
    } else {
        h264
    }
}

/// The NVIDIA driver OBS's NVENC needs: 570 since OBS 32.2 (its release notes: NVIDIA SDK 13),
/// 531.61 for OBS 30.x (the OBS forum figure).
fn nvidia_driver(obs_version: &str) -> &'static str {
    let mut v = obs_version
        .split('.')
        .map(|p| p.parse::<u32>().unwrap_or(0));
    let (major, minor) = (v.next().unwrap_or(0), v.next().unwrap_or(0));
    if (major, minor) >= (32, 2) {
        "570"
    } else {
        "531.61"
    }
}

fn label(key: &str, v: i64) -> &'static str {
    match (key, v) {
        ("ndi_bw_mode", 0) => "highest",
        ("ndi_bw_mode", 1) => "lowest",
        ("ndi_bw_mode", _) => "audio_only",
        ("latency", 0) => "normal",
        ("latency", 1) => "low",
        ("latency", _) => "lowest",
        ("ndi_sync", 1) => "network",
        ("ndi_sync", _) => "source_timing",
        ("yuv_range", 2) => "Full",
        ("yuv_range", _) => "Partial",
        ("yuv_colorspace", 1) => "601",
        ("yuv_colorspace", 3) => "2100",
        _ => "709",
    }
}

/// Every check on one scan: the open findings (unordered) and what could not be read.
pub fn check(scan: &Scan) -> (Vec<Found>, Vec<pb::NotChecked>) {
    let own = &scan.own;
    let mut out = Vec::new();
    let mut not = Vec::new();
    let mut not_checked = |check: Check, app: App, expected: &str| {
        not.push(pb::NotChecked {
            kind: check.into(),
            app: app.into(),
            expected: expected.to_owned(),
        })
    };
    let ours = fps_text(own.rate);
    let same = |a: (u32, u32), b: (u32, u32)| {
        (a.0 as f64 / a.1.max(1) as f64 - b.0 as f64 / b.1.max(1) as f64).abs() < 0.001
    };
    // When vMix is the hub, follow its master rate. Without that clock, a
    // direct comparison only makes sense on an active myPresenter route.
    let hub = scan.vmix_format.filter(|f| f.rate.0 > 0);
    if let Some(f) = hub {
        if !same(own.rate, f.rate) {
            // only the rates myPresenter runs at (25 fps, say, stays a manual step)
            let fix = crate::rate::FrameRate::from_fps(f.rate.0 as f64 / f.rate.1 as f64)
                .map(|r| Fix::Rate(r.to_string()));
            out.push(found(
                "frame_rate.mypresenter".into(),
                Check::FrameRate,
                App::Mypresenter,
                false,
                15,
                "myPresenter",
                ours.clone(),
                fps_text(f.rate),
                fix,
                false, // it changes what every output sends, at once: the operator's call
            ));
        }
        if f.sample_rate != 0 && f.sample_rate != 48_000 {
            out.push(found(
                "sample_rate.vmix".into(),
                Check::SampleRate,
                App::Vmix,
                false,
                5,
                "vMix",
                f.sample_rate.to_string(),
                "48000".into(),
                None,
                false,
            ));
        }
    } else if scan.vmix.is_some() {
        not_checked(Check::FrameRate, App::Vmix, "");
    }

    // Our screens that key over a picture: a look shows slides there without its background.
    for s in own
        .screens
        .iter()
        .filter(|s| sender(s).is_some() && !s.alpha)
    {
        let keyed: Vec<&str> = own
            .looks
            .iter()
            .filter(|l| {
                l.screens
                    .iter()
                    .any(|sl| sl.screen_id == s.id && sl.foreground && !sl.background)
            })
            .map(|l| l.name.as_str())
            .collect();
        if !keyed.is_empty() {
            let fix = Fix::Screens(vec![(s.id.clone(), ScreenSet::Alpha(true))]);
            out.push(found(
                format!("alpha.{}", s.id),
                Check::Alpha,
                App::Mypresenter,
                true,
                20,
                &s.name,
                "off".into(),
                keyed.join(", "),
                Some(fix),
                true,
            ));
        }
    }
    if let Some((device, rate)) = &scan.device
        && *rate != 48_000
    {
        out.push(found(
            "sample_rate.mypresenter".into(),
            Check::SampleRate,
            App::Mypresenter,
            false,
            5,
            device,
            rate.to_string(),
            "48000".into(),
            None,
            false,
        ));
    }
    if let Some(link) = &scan.link
        && let Some(mbps) = link.mbps
        && mbps < 1000
    {
        out.push(found(
            "link_speed".into(),
            Check::LinkSpeed,
            App::Network,
            false,
            15,
            &link.name,
            mbps.to_string(),
            "1000".into(),
            None,
            false,
        ));
    }
    // Who names each of our screens: vMix inputs and OBS sources that are on (for the receiver check).
    let mut namers: BTreeMap<&str, Vec<String>> = BTreeMap::new();

    match &scan.vmix {
        None => {}
        Some(Err(e)) => out.push(unreachable(App::Vmix, e)),
        Some(Ok(v)) => {
            let mut replaced: BTreeMap<&str, Vec<&VmixInput>> = BTreeMap::new();
            for i in v
                .inputs
                .iter()
                .filter(|i| i.kind.eq_ignore_ascii_case("NDI"))
            {
                if let (Some((s, _)), Some(f)) = (screen_for(own, &i.title), hub)
                    && f.size.0 > 0
                    && (s.width, s.height) != f.size
                    && !out
                        .iter()
                        .any(|x| x.finding.id == format!("resolution.vmix.{}", s.id))
                {
                    // vMix is the hub: our screen takes its size (by hand, in Screens)
                    out.push(found(
                        format!("resolution.vmix.{}", s.id),
                        Check::Resolution,
                        App::Mypresenter,
                        false,
                        10,
                        &s.name,
                        format!("{}x{}", s.width, s.height),
                        format!("{}x{}", f.size.0, f.size.1),
                        None,
                        false,
                    ));
                }
                match screen_for(own, &i.title) {
                    Some((s, Match::Ours)) => {
                        namers.entry(&s.id).or_default().push(i.title.clone())
                    }
                    Some((s, _)) => replaced.entry(&s.id).or_default().push(i),
                    None => {}
                }
            }
            for (id, inputs) in replaced {
                let s = own.screens.iter().find(|s| s.id == id).expect("screen");
                let to = full_name(&own.host, s).expect("an NDI screen");
                let fix = Fix::VmixSource(
                    inputs
                        .iter()
                        .map(|i| (i.key.clone(), i.title.clone(), to.clone()))
                        .collect(),
                );
                let names: Vec<String> = inputs
                    .iter()
                    .map(|i| format!("{} {}", i.number, i.title))
                    .collect();
                out.push(found(
                    format!("ndi_source.vmix.{id}"),
                    Check::NdiSource,
                    App::Vmix,
                    false,
                    10,
                    &names.join(", "),
                    inputs[0].title.clone(),
                    to,
                    Some(fix),
                    false, // it switches the LED wall to myPresenter: only at cutover, by hand
                ));
            }
        }
    }

    let saved = scan.obs.is_none() && scan.saved_obs.is_some();
    match scan
        .obs
        .as_ref()
        .map(Result::as_ref)
        .or_else(|| scan.saved_obs.as_ref().map(Ok))
    {
        None => {}
        Some(Err(e)) => out.push(unreachable(App::Obs, e)),
        Some(Ok(o)) => {
            let first = out.len();
            let param = |k: &str| o.params.get(k).map(String::as_str).unwrap_or("");
            if let Some(f) = hub
                && o.fps.0 > 0
                && !same(o.fps, f.rate)
            {
                let fix = Fix::ObsVideo { from: o.fps, to: f.rate };
                out.push(found(
                    "frame_rate.obs".into(),
                    Check::FrameRate,
                    App::Obs,
                    false,
                    15,
                    "OBS",
                    fps_text(o.fps),
                    fps_text(f.rate),
                    Some(fix),
                    true,
                ));
            }
            // OBS's NDI sources that receive one of our screens (or the ProPresenter output it replaces)
            let mut replaced: BTreeMap<&str, Vec<&NdiSource>> = BTreeMap::new();
            let mut sizes: BTreeMap<&str, &Screen> = BTreeMap::new();
            let mut direct_input = false;
            for src in &o.ndi {
                let Some((s, m)) = screen_for(own, src.source()) else {
                    continue;
                };
                sizes.insert(&s.id, s);
                match m {
                    Match::Ours => {
                        if src.active {
                            direct_input = true;
                            namers.entry(&s.id).or_default().push(src.name.clone());
                        }
                    }
                    _ => replaced.entry(&s.id).or_default().push(src),
                }
                let setting = |key: &str, check: Check, critical: bool, weight: u32| {
                    let (now, want) = (src.int(key), default_of(key));
                    (now != want).then(|| {
                        let fix = Fix::ObsInputs(vec![src.change(json!({ key: want }))]);
                        found(
                            format!("{key}.obs.{}", src.name),
                            check,
                            App::Obs,
                            critical,
                            weight,
                            &src.name,
                            label(key, now).into(),
                            label(key, want).into(),
                            Some(fix),
                            true,
                        )
                    })
                };
                out.extend(setting("ndi_bw_mode", Check::NdiBandwidth, true, 25));
                if !src.unbuffered_video_only() {
                    out.extend(setting("latency", Check::NdiLatency, false, 5));
                }
                out.extend(setting("ndi_sync", Check::NdiSync, false, 5));
                let (range, space) = (src.int("yuv_range"), src.int("yuv_colorspace"));
                if (range, space) != (default_of("yuv_range"), default_of("yuv_colorspace")) {
                    let fix = Fix::ObsInputs(vec![src.change(
                        json!({"yuv_range": default_of("yuv_range"), "yuv_colorspace": default_of("yuv_colorspace")}),
                    )]);
                    out.push(found(
                        format!("colour.obs.{}", src.name),
                        Check::Colour,
                        App::Obs,
                        false,
                        10,
                        &src.name,
                        format!(
                            "{} {}",
                            label("yuv_colorspace", space),
                            label("yuv_range", range)
                        ),
                        "709 Partial".into(),
                        Some(fix),
                        true,
                    ));
                }
            }
            if (saved || direct_input) && hub.is_none()
                && own.rate.0 > 0 && own.rate.1 > 0 && o.fps.0 > 0 && o.fps.1 > 0
                && !same(o.fps, own.rate)
            {
                out.push(found(
                    if saved { "frame_rate.obs_profile" } else { "frame_rate.obs_input" }.into(),
                    Check::FrameRate,
                    App::Obs,
                    false,
                    15,
                    "OBS",
                    fps_text(o.fps),
                    fps_text(own.rate),
                    None,
                    false,
                ));
            }
            for (id, sources) in replaced {
                let s = sizes[id];
                let to = full_name(&own.host, s).expect("an NDI screen");
                let fix = Fix::ObsInputs(
                    sources
                        .iter()
                        .map(|src| src.change(json!({"ndi_source_name": to})))
                        .collect(),
                );
                let names: Vec<&str> = sources.iter().map(|src| src.name.as_str()).collect();
                out.push(found(
                    format!("ndi_source.obs.{id}"),
                    Check::NdiSource,
                    App::Obs,
                    false,
                    10,
                    &names.join(", "),
                    sources[0].source().to_owned(),
                    to,
                    Some(fix),
                    false, // it switches the stream's lyrics to myPresenter: at cutover, by hand
                ));
            }
            for s in sizes.values() {
                if o.base.0 > 0 && (s.width, s.height) != o.base {
                    // changing OBS's canvas moves every scene's layout: by hand
                    out.push(found(
                        format!("resolution.obs.{}", s.id),
                        Check::Resolution,
                        App::Obs,
                        false,
                        10,
                        &s.name,
                        format!("{}x{}", o.base.0, o.base.1),
                        format!("{}x{}", s.width, s.height),
                        None,
                        false,
                    ));
                }
            }
            // the stream: encoder, bitrate, keyframes
            let advanced = param("Output.Mode") == "Advanced";
            let encoder = if advanced {
                param("AdvOut.Encoder")
            } else {
                param("SimpleOutput.StreamEncoder")
            };
            let driver = nvidia_driver(&o.version);
            if matches!(encoder, "x264" | "x264_lowcpu" | "obs_x264") {
                out.push(found(
                    "encoder.obs".into(),
                    Check::Encoder,
                    App::Obs,
                    false,
                    10,
                    "OBS",
                    encoder.into(),
                    driver.into(),
                    None,
                    false,
                ));
            } else if encoder.contains("nvenc") {
                // obs-websocket cannot tell whether NVENC works; OBS falls back to x264 when the driver
                // is too old. shortcut: OBS using 25 % CPU or more while it streams counts as that sign;
                // read OBS's log ("NVENC ... outdated_driver") if OBS ever exposes it.
                if o.streaming && o.cpu >= 25.0 {
                    out.push(found(
                        "encoder.obs".into(),
                        Check::Encoder,
                        App::Obs,
                        false,
                        10,
                        "OBS",
                        format!("{encoder}, CPU {:.0} %", o.cpu),
                        driver.into(),
                        None,
                        false,
                    ));
                } else if !saved {
                    not_checked(Check::Encoder, App::Obs, driver);
                }
            }
            let fps = o.fps.0 as f64 / o.fps.1.max(1) as f64;
            let (min, rec) = youtube_kbps(o.output.1, fps, encoder);
            let kbps = if saved && advanced {
                param("Stream.bitrate").parse().ok()
            } else if advanced {
                // Advanced mode keeps the bitrate in streamEncoder.json: measured from the stream instead
                scan.stream_window
                    .filter(|w| o.streaming && w.0 >= 20.0)
                    .map(|(secs, _, _, bytes)| (bytes as f64 * 8.0 / secs / 1000.0) as u32)
            } else {
                param("SimpleOutput.VBitrate").parse().ok()
            };
            match kbps {
                Some(k) if k < rec => {
                    let fix = (!advanced).then(|| Fix::ObsParams {
                        params: vec![(
                            "SimpleOutput".into(),
                            "VBitrate".into(),
                            param("SimpleOutput.VBitrate").into(),
                            rec.to_string(),
                        )],
                        reset: false,
                    });
                    out.push(found(
                        "bitrate.obs".into(),
                        Check::Bitrate,
                        App::Obs,
                        false,
                        if k < min { 10 } else { 5 },
                        "OBS",
                        k.to_string(),
                        rec.to_string(),
                        fix,
                        false, // a higher bitrate needs the upload to carry it
                    ));
                }
                Some(_) => {}
                None => not_checked(Check::Bitrate, App::Obs, &rec.to_string()),
            }
            // This setting is in seconds. A value of 0 delegates to the service.
            match param("Stream.keyint_sec").parse::<u32>() {
                Ok(2) => {}
                Ok(n) if n > 0 => out.push(found(
                    "keyframe.obs".into(),
                    Check::Keyframe,
                    App::Obs,
                    false,
                    5,
                    "OBS",
                    n.to_string(),
                    "2".into(),
                    None,
                    false,
                )),
                _ => not_checked(Check::Keyframe, App::Obs, "2"),
            }
            let rate = param("Audio.SampleRate");
            if !rate.is_empty() && rate != "48000" {
                let fix = Fix::ObsParams {
                    params: vec![("Audio".into(), "SampleRate".into(), rate.into(), "48000".into())],
                    reset: false,
                };
                out.push(found(
                    "sample_rate.obs".into(),
                    Check::SampleRate,
                    App::Obs,
                    false,
                    5,
                    "OBS",
                    rate.into(),
                    "48000".into(),
                    Some(fix),
                    true,
                ));
            }
            let colour = (
                param("Video.ColorFormat"),
                param("Video.ColorSpace"),
                param("Video.ColorRange"),
            );
            if !colour.0.is_empty()
                && (!matches!(colour.0, "NV12" | "I420")
                    || colour.1 != "709"
                    || colour.2 != "Partial")
            {
                let fix = Fix::ObsParams {
                    params: vec![
                        ("Video".into(), "ColorFormat".into(), colour.0.into(), "NV12".into()),
                        ("Video".into(), "ColorSpace".into(), colour.1.into(), "709".into()),
                        ("Video".into(), "ColorRange".into(), colour.2.into(), "Partial".into()),
                    ],
                    reset: true,
                };
                out.push(found(
                    "colour.obs".into(),
                    Check::Colour,
                    App::Obs,
                    false,
                    10,
                    "OBS",
                    format!("{} {} {}", colour.0, colour.1, colour.2),
                    "NV12 709 Partial".into(),
                    Some(fix),
                    true,
                ));
            }
            if !saved && let Some(render) = scan.render_window
                && render.seconds >= 20 && u64::from(render.missed) * 100 > u64::from(render.frames)
                && render.frames > 0
            {
                let pct = 100.0 * f64::from(render.missed) / f64::from(render.frames);
                out.push(found(
                    "render_lag.obs".into(),
                    Check::ObsRenderLag,
                    App::Obs,
                    false,
                    10,
                    "OBS",
                    format!("{pct:.2}"),
                    "1".into(),
                    None,
                    false,
                ));
            }
            if let Some((_, skipped, total, _)) = scan
                .stream_window
                .filter(|w| o.streaming && w.0 >= 20.0 && w.2 > 0)
            {
                let pct = 100.0 * skipped as f64 / total as f64;
                if pct > 1.0 {
                    out.push(found(
                        "skipped_frames.obs".into(),
                        Check::SkippedFrames,
                        App::Obs,
                        true,
                        25,
                        "OBS",
                        format!("{pct:.1}"),
                        "1".into(),
                        None,
                        false,
                    ));
                }
            }
            if o.streaming && o.stream.congestion > 0.1 {
                out.push(found(
                    "congestion.obs".into(),
                    Check::Congestion,
                    App::Obs,
                    false,
                    10,
                    "OBS",
                    format!("{:.0}", o.stream.congestion * 100.0),
                    "10".into(),
                    None,
                    false,
                ));
            }
            if saved {
                for f in &mut out[first..] {
                    f.fix = None;
                    f.finding.fix = FixKind::Manual.into();
                    f.finding.safe = false;
                    // A streaming recommendation is advisory on the LED-only booth.
                    if stream_setting(f.finding.kind()) {
                        f.finding.weight = 0;
                    }
                }
            }
        }
    }

    // A single stall can affect all network feeds. Report its impact once, with
    // the affected active screens and the longest of their latest gaps.
    let mut gap = 0;
    let mut affected = Vec::new();
    let mut video_loss = 0;
    let mut delayed = Vec::new();
    for o in &scan.receivers {
        if (o.receivers > 0 || o.program || o.preview)
            && let Some(screen) = own.screens.iter().find(|s| s.id == o.screen_id)
        {
            if o.recent_audio_gap != 0 {
                gap = gap.max(o.recent_audio_gap);
                affected.push(screen.name.as_str());
            }
            if o.video_overrun_permille != 0 {
                video_loss = video_loss.max(o.video_overrun_permille);
                delayed.push(screen.name.as_str());
            }
        }
    }
    if gap > 0 {
        out.push(found(
            "output_audio_gap".into(),
            Check::OutputAudioGap,
            App::Mypresenter,
            false,
            10,
            &affected.join(", "),
            gap.div_ceil(48).to_string(),
            String::new(),
            None,
            false,
        ));
    }

    if video_loss > 0 {
        out.push(found(
            "output_video_overrun".into(),
            Check::OutputVideoOverrun,
            App::Mypresenter,
            false,
            10,
            &delayed.join(", "),
            format!("{:.1}", video_loss as f64 / 10.0),
            "1".into(),
            None,
            false,
        ));
    }

    if let Some(taken) = own.library.restored {
        out.push(found("library_restored".into(), Check::Unspecified, App::Mypresenter, true, 20, "",
            (taken * 1000).to_string(), String::new(), None, false));
    }

    if own.library.backup_failed {
        out.push(found("library_backup_failed".into(), Check::Unspecified, App::Mypresenter, false, 10, "",
            String::new(), String::new(), None, false));
    }

    // Without our rule Windows Firewall can keep out what connects in: NDI and OMT receivers on
    // other computers, a guest laptop on this network. Not safe: it needs an administrator.
    let inbound = |s: &Screen| s.output.starts_with("ndi:") || s.output.starts_with("omt:");
    if scan.firewall == Some(false) && (scan.laptop || own.screens.iter().any(inbound)) {
        out.push(found("firewall".into(), Check::Unspecified, App::Mypresenter, false, 10, "",
            String::new(), String::new(), Some(Fix::Firewall), false));
    }

    // It shows its last picture, or the background of the song when it never sent one.
    if !scan.cameras.is_empty() {
        out.push(found("camera".into(), Check::Camera, App::Mypresenter, false, 15, &scan.cameras.join(", "),
            String::new(), String::new(), None, false));
    }

    // If a receiver already reports the consequence, do not deduct twice
    // for the same missed frames. An idle decoder or an intentionally
    // disabled audio route has no penalty until something sounds.
    if let Some(b) = &scan.booth {
        let mut warn = |key: &str, kind: Check, critical, weight, actual, expected| {
            out.push(found(key.into(), kind, App::Mypresenter, critical, weight, "",
                actual, expected, None, false));
        };
        if b.stale {
            warn("render_stalled", Check::RenderStalled, true, 40, String::new(), String::new());
        } else {
            if b.software_renderer {
                warn("software_renderer", Check::Renderer, false, 10, b.adapter.clone(), String::new());
            }
            if b.audio() == pb::AudioSink::Unavailable {
                warn("audio_sink", Check::AudioSink, true, 25, String::new(), String::new());
            }
            if b.audio() == pb::AudioSink::Unheard {
                warn("audio_unheard", Check::AudioSink, false, 10, String::new(), String::new());
            }
            if b.failed_videos != 0 {
                warn("decoder", Check::Decoder, true, 25, b.failed_videos.to_string(), String::new());
            }
            // Wait for at least five seconds, so opening the first output
            // doesn't trigger a warning based on a handful of frames.
            if video_loss == 0 && b.work_p99_us > b.frame_budget_us
                && u64::from(b.frames) * u64::from(b.frame_budget_us) >= 5_000_000 {
                let ms = |us| format!("{:.1}", f64::from(us) / 1000.);
                warn("frame_budget", Check::FrameBudget, false, 10,
                    ms(b.work_p99_us), ms(b.frame_budget_us));
            }
        }
    }

    // The renderer samples only physical destinations. Never infer a missing
    // projector from the NDI counters or a previous route for the same screen.
    if let Some(b) = scan.booth.as_ref().filter(|b| !b.stale) {
        for link in &b.displays {
            if !link.window_failed && link.width > 0 && link.height > 0 {
                continue;
            }
            let Some(s) = own
                .screens
                .iter()
                .find(|s| s.id == link.screen_id && (s.output.starts_with("display:") || s.output.starts_with("sdi:")))
            else {
                continue;
            };
            out.push(found(
                format!("display.{}", s.id),
                Check::DisplayUnavailable,
                App::Mypresenter,
                false,
                15,
                &s.name,
                match link.sdi_problem() {
                    _ if link.window_failed => "window",
                    // the card has not answered yet
                    api::pb::SdiProblem::Unspecified if s.output.starts_with("sdi:") => continue,
                    api::pb::SdiProblem::Unspecified => "missing",
                    api::pb::SdiProblem::NotConnected => "card",
                    api::pb::SdiProblem::InUse => "busy",
                    api::pb::SdiProblem::Format => "format",
                    api::pb::SdiProblem::NoKey => "key",
                }
                .into(),
                String::new(),
                None,
                false,
            ));
        }
    }

    // Our NDI screens that vMix or OBS names but nobody receives.
    for o in &scan.receivers {
        if o.receivers > 0 || o.program || o.preview {
            continue;
        }
        let (Some(s), Some(names)) = (
            own.screens.iter().find(|s| s.id == o.screen_id),
            namers.get(o.screen_id.as_str()),
        ) else {
            continue;
        };
        out.push(found(
            format!("no_receiver.{}", s.id),
            Check::NoReceiver,
            App::Mypresenter,
            true,
            25,
            &s.name,
            "0".into(),
            names.join(", "),
            None,
            false,
        ));
    }
    (out, not)
}

fn unreachable(app: App, problem: &str) -> Found {
    let name = if app == App::Obs { "obs" } else { "vmix" };
    found(
        format!("unreachable.{name}"),
        Check::Unreachable,
        app,
        false,
        10,
        if app == App::Obs { "OBS" } else { "vMix" },
        problem.to_owned(),
        String::new(),
        None,
        false,
    )
}

fn stream_setting(check: Check) -> bool {
    matches!(check, Check::Bitrate | Check::Keyframe | Check::Encoder)
}

/// A saved OBS streaming suggestion stays in the report for review. It must
/// not turn a healthy LED path amber or hide an NDI feed with no receiver.
/// Active measurements, failed fixes and critical findings still count.
pub fn score(findings: &[pb::HealthFinding]) -> (u32, pb::HealthLevel) {
    let open = findings.iter().filter(|f| f.state() != FixState::Fixed);
    let (mut lost, mut level) = (0u32, pb::HealthLevel::Ok);
    for f in open {
        if f.weight == 0
            && !f.critical
            && f.app() == App::Obs
            && f.state() == FixState::Open
            && f.fix() == FixKind::Manual
            && stream_setting(f.kind())
        {
            continue;
        }
        lost += f.weight;
        level = level.max(if f.critical {
            pb::HealthLevel::Critical
        } else {
            pb::HealthLevel::Warning
        });
    }
    (100u32.saturating_sub(lost), level)
}

// ---------------------------------------------------------------- reading OBS and vMix

/// An obs-websocket 5 connection (JSON), authenticated like OBS asks.
pub struct ObsClient {
    ws: tungstenite::WebSocket<TcpStream>,
    id: u64,
}

#[derive(Debug)]
pub struct ObsError {
    pub code: i64,
    pub comment: String,
}

/// obs-websocket's RequestStatus::OutputRunning: OBS refuses while it streams or records.
const OUTPUT_RUNNING: i64 = 500;

impl ObsClient {
    pub fn connect(host: &str, port: u16, password: Option<&str>) -> Result<ObsClient, String> {
        let addr = (host, port)
            .to_socket_addrs()
            .map_err(|e| format!("{host}: {e}"))?
            .next()
            .ok_or_else(|| format!("{host}: no address"))?;
        let tcp = TcpStream::connect_timeout(&addr, TIMEOUT).map_err(|e| format!("{addr}: {e}"))?;
        tcp.set_read_timeout(Some(TIMEOUT))
            .map_err(|e| e.to_string())?;
        tcp.set_write_timeout(Some(TIMEOUT))
            .map_err(|e| e.to_string())?;
        use tungstenite::client::IntoClientRequest;
        let mut req = format!("ws://{host}:{port}")
            .into_client_request()
            .map_err(|e| e.to_string())?;
        req.headers_mut().insert(
            "Sec-WebSocket-Protocol",
            tungstenite::http::HeaderValue::from_static("obswebsocket.json"),
        );
        let (ws, _) = tungstenite::client(req, tcp).map_err(|e| format!("obs-websocket: {e}"))?;
        let mut c = ObsClient { ws, id: 0 };
        let hello = c.recv()?;
        let mut identify = json!({"rpcVersion": 1, "eventSubscriptions": 0});
        if let Some(auth) = hello["d"].get("authentication") {
            let password =
                password.ok_or("OBS asks for a password and none is stored on this computer")?;
            identify["authentication"] = json!(api::auth_response(
                password,
                auth["salt"].as_str().unwrap_or(""),
                auth["challenge"].as_str().unwrap_or("")
            ));
        }
        c.send(json!({"op": 1, "d": identify}))?;
        match c.recv() {
            Ok(m) if m["op"] == 2 => Ok(c),
            _ => Err("OBS refused the password".into()),
        }
    }

    fn send(&mut self, v: Value) -> Result<(), String> {
        self.ws
            .send(tungstenite::Message::text(v.to_string()))
            .map_err(|e| format!("obs-websocket: {e}"))
    }

    fn recv(&mut self) -> Result<Value, String> {
        loop {
            match self.ws.read().map_err(|e| format!("obs-websocket: {e}"))? {
                tungstenite::Message::Text(t) => {
                    return serde_json::from_str(&t).map_err(|e| format!("obs-websocket: {e}"));
                }
                tungstenite::Message::Close(f) => {
                    return Err(format!(
                        "OBS closed the connection{}",
                        f.map(|f| format!(": {}", f.reason)).unwrap_or_default()
                    ));
                }
                _ => {}
            }
        }
    }

    fn call(&mut self, kind: &str, data: Value) -> Result<Value, ObsError> {
        self.id += 1;
        let id = self.id.to_string();
        let io = |comment: String| ObsError { code: -1, comment };
        self.send(
            json!({"op": 6, "d": {"requestType": kind, "requestId": id, "requestData": data}}),
        )
        .map_err(io)?;
        loop {
            let m = self.recv().map_err(io)?;
            if m["op"] == 7 && m["d"]["requestId"] == id.as_str() {
                let status = &m["d"]["requestStatus"];
                if status["result"] == true {
                    return Ok(m["d"]["responseData"].clone());
                }
                return Err(ObsError {
                    code: status["code"].as_i64().unwrap_or(0),
                    comment: status["comment"].as_str().unwrap_or(kind).to_owned(),
                });
            }
        }
    }

    /// A request that changes nothing; anything else is refused here.
    pub fn read(&mut self, kind: &str, data: Value) -> Result<Value, ObsError> {
        assert!(
            READS.contains(&kind),
            "{kind} is not a read the health check may send"
        );
        self.call(kind, data)
    }

    /// A change, only for an approved fix.
    fn write(
        &mut self,
        kind: &str,
        data: Value,
        probe: &crate::diagnostics::Probe,
    ) -> Result<Value, ObsError> {
        assert!(
            WRITES.contains(&kind),
            "{kind} is not a change the health check may send"
        );
        // OBS lets profile and input changes through even if an output started
        // after the last poll. Check immediately before every write, including undo.
        let stream = self.read("GetStreamStatus", Value::Null)?;
        if stream["outputActive"] != false
            || stream["outputReconnecting"] == true
            || self.read("GetRecordStatus", Value::Null)?["outputActive"] != false
        {
            return Err(ObsError {
                code: OUTPUT_RUNNING,
                comment: "OBS is streaming or recording".into(),
            });
        }
        if probe.is_live() {
            return Err(ObsError {
                code: OUTPUT_RUNNING,
                comment: "myPresenter is live".into(),
            });
        }
        self.call(kind, data)
    }

    /// Everything the checks need; `full` also reads the profile and the NDI sources (else `last`'s).
    pub fn scan(&mut self, full: bool, last: Option<&Obs>) -> Result<Obs, String> {
        let e = |e: ObsError| e.comment;
        let mut o = match last {
            Some(l) if !full => l.clone(),
            _ => {
                let v = self.read("GetVersion", Value::Null).map_err(e)?;
                Obs {
                    version: v["obsVersion"].as_str().unwrap_or("").into(),
                    websocket: v["obsWebSocketVersion"].as_str().unwrap_or("").into(),
                    ..Default::default()
                }
            }
        };
        let n = |v: &Value, k: &str| v[k].as_u64().unwrap_or(0);
        let video = self.read("GetVideoSettings", Value::Null).map_err(e)?;
        o.fps = (
            n(&video, "fpsNumerator") as u32,
            n(&video, "fpsDenominator") as u32,
        );
        o.base = (
            n(&video, "baseWidth") as u32,
            n(&video, "baseHeight") as u32,
        );
        o.output = (
            n(&video, "outputWidth") as u32,
            n(&video, "outputHeight") as u32,
        );
        let stats = self.read("GetStats", Value::Null).map_err(e)?;
        o.cpu = stats["cpuUsage"].as_f64().unwrap_or(0.0);
        o.render = stats["renderSkippedFrames"].as_u64().zip(stats["renderTotalFrames"].as_u64());
        let st = self.read("GetStreamStatus", Value::Null).map_err(e)?;
        o.streaming = st["outputActive"].as_bool().ok_or("OBS stream status unavailable")?;
        o.reconnecting = st["outputReconnecting"] == true;
        o.stream = StreamSample {
            skipped: n(&st, "outputSkippedFrames"),
            total: n(&st, "outputTotalFrames"),
            bytes: n(&st, "outputBytes"),
            congestion: st["outputCongestion"].as_f64().unwrap_or(0.0),
        };
        let recording = self.read("GetRecordStatus", Value::Null).map_err(e)?;
        o.recording = recording["outputActive"].as_bool().ok_or("OBS recording status unavailable")?;
        o.paused = o.recording && recording["outputPaused"] == true;
        // A restricted scene name must not hide the stream and recording checks.
        o.program = self.read("GetCurrentProgramScene", Value::Null).ok().and_then(|scene|
            scene["currentProgramSceneName"].as_str().map(|n| n.chars().take(120).collect())).unwrap_or_default();
        if full || last.is_none() {
            o.params.clear();
            for (cat, name) in PARAMS {
                let r = self
                    .read(
                        "GetProfileParameter",
                        json!({"parameterCategory": cat, "parameterName": name}),
                    )
                    .map_err(e)?;
                let v = r["parameterValue"]
                    .as_str()
                    .or(r["defaultParameterValue"].as_str())
                    .unwrap_or("");
                o.params.insert(format!("{cat}.{name}"), v.to_owned());
            }
            o.ndi.clear();
            let list = self
                .read("GetInputList", json!({"inputKind": "ndi_source"}))
                .map_err(e)?;
            for i in list["inputs"].as_array().into_iter().flatten() {
                let name = i["inputName"].as_str().unwrap_or("").to_owned();
                let settings = self
                    .read("GetInputSettings", json!({"inputName": name}))
                    .map_err(e)?["inputSettings"]
                    .clone();
                o.ndi.push(NdiSource {
                    name,
                    settings,
                    active: false,
                });
            }
        }
        for src in &mut o.ndi {
            src.active = self
                .read("GetSourceActive", json!({"sourceName": src.name}))
                .map_err(e)?["videoActive"]
                == true;
        }
        self.observe(&mut o);
        o.observed = now_ms() as u64;
        Ok(o)
    }
}

fn agent() -> ureq::Agent {
    ureq::Agent::config_builder()
        .timeout_global(Some(TIMEOUT))
        .http_status_as_error(true)
        .build()
        .into()
}

pub(crate) fn vmix_get(url: &str) -> Result<String, String> {
    agent()
        .get(url)
        .call()
        .map_err(|e| e.to_string())?
        .body_mut()
        .read_to_string()
        .map_err(|e| e.to_string())
}

/// vMix's state from its web API's XML.
pub fn parse_vmix(xml: &str) -> Result<Vmix, String> {
    let doc = roxmltree::Document::parse(xml).map_err(|e| format!("vMix XML: {e}"))?;
    let root = doc.root_element();
    let child = |name: &str| root.children().find(|n| n.has_tag_name(name));
    let text = |name: &str| {
        child(name)
            .and_then(|n| n.text())
            .unwrap_or("")
            .trim()
            .to_owned()
    };
    if !root.has_tag_name("vmix") { return Err("Expected vMix XML".into()); }
    let status = |name| match text(name).to_ascii_lowercase().as_str() {
        "true" => Some(true),
        "false" => Some(false),
        _ => None,
    };
    Ok(Vmix {
        observed: now_ms() as u64,
        version: text("version"),
        streaming: status("streaming"),
        recording: status("recording"),
        inputs: child("inputs")
            .into_iter()
            .flat_map(|i| i.children().filter(|n| n.has_tag_name("input")))
            .map(|n| VmixInput {
                muted: n.attribute("muted").and_then(|s| s.to_ascii_lowercase().parse().ok()),
                audio: ["meterF1","meterF2"].into_iter()
                    .filter_map(|a| n.attribute(a)?.parse::<f32>().ok().filter(|v| v.is_finite()))
                    .map(|v| v > 0.).reduce(|a,b| a || b),
                key: n.attribute("key").unwrap_or("").into(),
                number: n
                    .attribute("number")
                    .and_then(|v| v.parse().ok())
                    .unwrap_or(0),
                kind: n.attribute("type").unwrap_or("").into(),
                title: {
                    let title = n.attribute("title").unwrap_or("");
                    // vMix 30 prefixes the default title. The NDI receiver
                    // and NDISelectSourceByName (including undo) do not.
                    if n.attribute("type")
                        .is_some_and(|v| v.eq_ignore_ascii_case("NDI"))
                    {
                        title.strip_prefix("NDI ").unwrap_or(title)
                    } else {
                        title
                    }
                    .into()
                },
                layers: n
                    .children()
                    .filter(|c| c.has_tag_name("overlay"))
                    .filter_map(|c| c.attribute("key").map(str::to_owned))
                    .collect(),
            })
            .collect(),
        active: text("active").parse().unwrap_or(0),
        overlays: child("overlays")
            .into_iter()
            .flat_map(|o| o.children().filter(|n| n.has_tag_name("overlay")))
            .filter_map(|n| n.text()?.trim().parse().ok())
            .collect(),
    })
}

/// vMix's master format from its settings: the user.config of the newest vMix on this computer, else
/// the copy vMix keeps in ProgramData. FrameRate is a frame's length in 100 ns (333333: 30 fps).
pub fn parse_vmix_settings(xml: &str) -> Option<VmixFormat> {
    let doc = roxmltree::Document::parse(xml).ok()?;
    let get = |name: &str| {
        doc.descendants()
            .find(|n| n.has_tag_name("setting") && n.attribute("name") == Some(name))
            .and_then(|n| n.children().find(|c| c.has_tag_name("value")))
            .and_then(|v| v.text())
            .map(str::trim)
    };
    let ticks: u32 = get("FrameRate")?.parse().ok().filter(|&t| t > 0)?;
    let size = get("OutputSize")
        .and_then(|v| v.split_once('x'))
        .and_then(|(w, h)| Some((w.parse().ok()?, h.parse().ok()?)))
        .unwrap_or((0, 0));
    Some(VmixFormat {
        rate: snap((10_000_000, ticks)),
        size,
        sample_rate: get("SampleRate").and_then(|v| v.parse().ok()).unwrap_or(0),
    })
}

/// A broadcast rate as its exact fraction (333333 ticks: 30/1; 333667: 30000/1001).
fn snap(r: (u32, u32)) -> (u32, u32) {
    let f = r.0 as f64 / r.1.max(1) as f64;
    [
        (24000, 1001),
        (24, 1),
        (25, 1),
        (30000, 1001),
        (30, 1),
        (50, 1),
        (60000, 1001),
        (60, 1),
    ]
    .into_iter()
    .find(|s| (s.0 as f64 / s.1 as f64 - f).abs() < 0.005)
    .unwrap_or(r)
}

// The vMix API does not provide its master frame rate. A local settings
// file must never be used to infer a different computer's master format.
fn local_vmix(url: &str) -> bool {
    let Ok(uri) = url.parse::<tungstenite::http::Uri>() else { return false; };
    let Some(host) = uri.host() else { return false; };
    host.eq_ignore_ascii_case("localhost") || host.eq_ignore_ascii_case(&host_name())
        || host == "[::1]" || host.parse::<Ipv4Addr>().is_ok_and(|ip| {
            ip.is_loopback() || adapters().iter().any(|(_, _, addresses)| addresses.contains(&ip))
        })
}

fn vmix_settings_file() -> Option<std::path::PathBuf> {
    let mut newest: Option<(std::time::SystemTime, std::path::PathBuf)> = None;
    let root =
        std::path::PathBuf::from(std::env::var_os("LOCALAPPDATA")?).join("StudioCoast_Pty_Ltd");
    for app in std::fs::read_dir(root).into_iter().flatten().flatten() {
        if !app.file_name().to_string_lossy().starts_with("vMix") {
            continue;
        }
        for version in std::fs::read_dir(app.path())
            .into_iter()
            .flatten()
            .flatten()
        {
            let file = version.path().join("user.config");
            if let Ok(t) = std::fs::metadata(&file).and_then(|m| m.modified())
                && newest.as_ref().is_none_or(|n| t > n.0)
            {
                newest = Some((t, file));
            }
        }
    }
    newest
        .map(|n| n.1)
        .or_else(|| Some(r"C:\ProgramData\vMix\settingbackups\current.config".into()))
        .filter(|p| p.exists())
}

/// vMix's API at the address set, and when that is this computer's loopback, at this computer's
/// network addresses too (the Web Controller may listen on those only).
fn vmix_candidates(url: &str) -> Vec<String> {
    let mut out = vec![url.to_owned()];
    for lo in ["http://127.0.0.1", "http://localhost"] {
        if let Some(rest) = url.strip_prefix(lo)
            && rest.starts_with([':', '/'])
        {
            out.extend(
                adapters()
                    .into_iter()
                    .flat_map(|a| a.2)
                    .filter(|ip| !ip.is_loopback())
                    .map(|ip| format!("http://{ip}{rest}")),
            );
        }
    }
    out
}

/// Percent-encoding for a query value.
fn query(v: &str) -> String {
    v.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                (b as char).to_string()
            }
            _ => format!("%{b:02X}"),
        })
        .collect()
}

// ---------------------------------------------------------------- this computer's link

/// The adapter that carries traffic toward `target` (OBS's computer, else NDI's multicast group)
/// and its link speed. No packet is sent: a UDP connect only picks the route.
pub fn link(target: &str) -> Option<Link> {
    let s = UdpSocket::bind("0.0.0.0:0").ok()?;
    s.connect(target).ok()?;
    let std::net::IpAddr::V4(ip) = s.local_addr().ok()?.ip() else {
        return None;
    };
    adapters()
        .into_iter()
        .find(|a| a.2.contains(&ip))
        .map(|(name, mbps, _)| Link { name, mbps })
}

#[cfg(windows)]
fn adapters() -> Vec<(String, Option<u64>, Vec<Ipv4Addr>)> {
    use windows_sys::Win32::NetworkManagement::IpHelper::{
        GAA_FLAG_SKIP_ANYCAST, GAA_FLAG_SKIP_DNS_SERVER, GAA_FLAG_SKIP_MULTICAST,
        GetAdaptersAddresses, IF_TYPE_SOFTWARE_LOOPBACK, IP_ADAPTER_ADDRESSES_LH,
    };
    use windows_sys::Win32::NetworkManagement::Ndis::IfOperStatusUp;
    use windows_sys::Win32::Networking::WinSock::{AF_INET, AF_UNSPEC, SOCKADDR_IN};
    let flags = GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER;
    let mut size = 32 * 1024u32;
    let mut buf: Vec<u64> = Vec::new(); // u64: aligned for the structures
    let mut ok = false;
    for _ in 0..3 {
        buf.resize((size as usize).div_ceil(8), 0);
        // SAFETY: `buf` holds `size` bytes; the call writes at most that and says how much it needs
        let r = unsafe {
            GetAdaptersAddresses(
                AF_UNSPEC as u32,
                flags,
                std::ptr::null(),
                buf.as_mut_ptr().cast(),
                &mut size,
            )
        };
        if r == 0 {
            ok = true;
            break;
        }
        if r != 111 {
            break; // anything but ERROR_BUFFER_OVERFLOW
        }
    }
    let mut out = Vec::new();
    if !ok {
        return out;
    }
    // SAFETY: on success `buf` holds a linked list of adapters whose pointers stay inside it
    unsafe {
        let mut p = buf.as_ptr() as *const IP_ADAPTER_ADDRESSES_LH;
        while let Some(a) = p.as_ref() {
            if a.OperStatus == IfOperStatusUp && a.IfType != IF_TYPE_SOFTWARE_LOOPBACK {
                let mut len = 0;
                while *a.FriendlyName.add(len) != 0 {
                    len += 1;
                }
                let name =
                    String::from_utf16_lossy(std::slice::from_raw_parts(a.FriendlyName, len));
                let mut ips = Vec::new();
                let mut u = a.FirstUnicastAddress;
                while let Some(ua) = u.as_ref() {
                    let sa = ua.Address.lpSockaddr;
                    if !sa.is_null() && (*sa).sa_family == AF_INET {
                        let sin = &*(sa as *const SOCKADDR_IN);
                        ips.push(Ipv4Addr::from(u32::from_be(sin.sin_addr.S_un.S_addr)));
                    }
                    u = ua.Next;
                }
                let bps = a.TransmitLinkSpeed;
                out.push((
                    name,
                    (bps > 0 && bps != u64::MAX).then_some(bps / 1_000_000),
                    ips,
                ));
            }
            p = a.Next;
        }
    }
    out
}

#[cfg(not(windows))]
fn adapters() -> Vec<(String, Option<u64>, Vec<Ipv4Addr>)> {
    let mut out: Vec<(String, Option<u64>, Vec<Ipv4Addr>)> = Vec::new();
    let mut list: *mut libc::ifaddrs = std::ptr::null_mut();
    // SAFETY: getifaddrs fills `list`, freed below; each entry's pointers are valid until then
    unsafe {
        if libc::getifaddrs(&mut list) != 0 {
            return out;
        }
        let mut p = list;
        while let Some(a) = p.as_ref() {
            if !a.ifa_addr.is_null() && (*a.ifa_addr).sa_family as i32 == libc::AF_INET {
                let name = std::ffi::CStr::from_ptr(a.ifa_name)
                    .to_string_lossy()
                    .into_owned();
                let sin = &*(a.ifa_addr as *const libc::sockaddr_in);
                let ip = Ipv4Addr::from(u32::from_be(sin.sin_addr.s_addr));
                #[cfg(not(target_os = "linux"))]
                let mbps = None;
                #[cfg(target_os = "linux")]
                let mbps = std::fs::read_to_string(format!("/sys/class/net/{name}/speed"))
                    .ok()
                    .and_then(|s| s.trim().parse::<i64>().ok())
                    .filter(|&s| s > 0)
                    .map(|s| s as u64);
                out.push((name, mbps, vec![ip]));
            }
            p = a.ifa_next;
        }
        libc::freeifaddrs(list);
    }
    out
}

// ---------------------------------------------------------------- the thread

/// A fix's progress for one finding.
#[derive(Clone, Debug)]
struct Applied {
    state: FixState,
    note: String,
    at: i64,
    undo: Option<Fix>,
    fix: Option<Fix>,
    /// The finding as it was when approved (shown as fixed once it is gone).
    finding: pb::HealthFinding,
    /// For a fix that needs OBS to start again: the OBS connection it was made on.
    obs_session: u64,
}

pub struct Studio {
    pub config: Config,
    probe: crate::diagnostics::Probe,
    own: Own,
    outputs: Outputs,
    /// The core's command queue: our own settings change through it, as any client's would.
    core: Option<mpsc::Sender<(api::Command, api::Reply)>>,
    /// Whether our firewall rule exists, shared with the core (GetSetup's ndi_firewall).
    firewall: Arc<AtomicBool>,
    /// When the missing rule was last looked for.
    firewall_looked: Option<Instant>,
    obs: Option<ObsClient>,
    /// Bumped on every new OBS connection: OBS that started again has applied what it waited for.
    obs_session: u64,
    last_obs: Option<Obs>,
    /// The vMix address that answered last (the one set, or this computer's network address).
    vmix_base: Option<String>,
    history: VecDeque<(Instant, StreamSample)>,
    render_history: RenderHistory,
    polls: u64,
    scan: Scan,
    found: Vec<Found>,
    not_checked: Vec<pb::NotChecked>,
    applied: HashMap<String, Applied>,
    checked_ms: i64,
    tested: HashMap<String, (String, u64)>,
    /// health.log: every fix and undo, one line each.
    pub log: Option<std::path::PathBuf>,
}

fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_millis() as i64)
}

impl Studio {
    pub fn new(
        config: Config,
        own: Own,
        outputs: Outputs,
        core: Option<mpsc::Sender<(api::Command, api::Reply)>>,
    ) -> Studio {
        Studio {
            config,
            probe: Default::default(),
            own,
            outputs,
            core,
            firewall: Arc::new(AtomicBool::new(true)), // found, until the core shares its check
            firewall_looked: None,
            obs: None,
            obs_session: 0,
            last_obs: None,
            vmix_base: None,
            history: VecDeque::new(),
            render_history: RenderHistory::default(),
            polls: 0,
            scan: Scan::default(),
            found: Vec::new(),
            not_checked: Vec::new(),
            applied: HashMap::new(),
            checked_ms: 0,
            tested: HashMap::new(),
            log: None,
        }
    }

    pub fn set_config(&mut self, config: Config) {
        // Finding IDs are reused on different computers. Approvals and undo
        // belong to the original destination.
        if config.obs != self.config.obs {
            self.applied.retain(|_, a| a.finding.app() != App::Obs);
        }
        if config.obs != self.config.obs || config.obs_password != self.config.obs_password {
            self.obs = None;
            self.last_obs = None;
            self.history.clear();
            self.render_history.0.clear();
        }
        if config.vmix != self.config.vmix {
            self.vmix_base = None;
            self.applied.retain(|_, a| {
                a.finding.app() != App::Vmix
                    && !(a.state == FixState::Waiting
                        && matches!(a.fix, Some(Fix::Rate(_) | Fix::ObsVideo { .. })))
            });
        }
        self.config = config;
    }

    /// Reads everything once (`full`: OBS's profile and sources too).
    fn read(&mut self, full: bool) {
        self.polls += 1;
        let full = full || self.polls % SLOW == 1;
        let mut scan = Scan {
            own: self.own.clone(),
            ..Default::default()
        };
        #[cfg(windows)]
        if self.config.obs.is_none() {
            scan.saved_obs = std::env::var_os("APPDATA")
                .and_then(|dir| profile::read(&std::path::PathBuf::from(dir).join("obs-studio")));
        }
        let out = self.config.audio_output.trim();
        if !out.is_empty() && out != "none" {
            let want = out.to_lowercase();
            scan.device = audio::device::devices()
                .unwrap_or_default()
                .into_iter()
                .find_map(|d| {
                    let hit = if out == "default" {
                        d.default
                    } else {
                        d.id == out || d.name.to_lowercase().contains(&want)
                    };
                    (hit && d.id != "null").then_some((d.name, d.rate))
                });
        }
        if let Some(url) = self.config.vmix.clone() {
            let mut tried = vmix_candidates(&url);
            if let Some(last) = self.vmix_base.take() {
                tried.retain(|u| *u != last);
                tried.insert(0, last);
            }
            let mut answer = Err(String::new());
            for u in tried {
                match vmix_get(&u).and_then(|x| parse_vmix(&x)) {
                    Ok(v) => {
                        self.vmix_base = Some(u);
                        answer = Ok(v);
                        break;
                    }
                    Err(e) if answer.as_ref().is_err_and(|a: &String| a.is_empty()) => {
                        answer = Err(e)
                    }
                    Err(_) => {}
                }
            }
            scan.vmix = Some(answer);
            scan.vmix_format = (self.config.vmix_settings.as_ref())
                .filter(|_| local_vmix(&url))
                .and_then(|f| std::fs::read_to_string(f).ok())
                .and_then(|x| parse_vmix_settings(&x));
        }
        if let Some((host, port)) = self.config.obs.clone() {
            if self.obs.is_none() {
                match ObsClient::connect(&host, port, self.config.obs_password.as_deref()) {
                    Ok(c) => {
                        self.obs = Some(c);
                        self.obs_session += 1;
                        self.last_obs = None;
                        self.history.clear();
                        self.render_history.0.clear();
                    }
                    Err(e) => scan.obs = Some(Err(e)),
                }
            }
            if let Some(c) = &mut self.obs {
                match c.scan(full, self.last_obs.as_ref()) {
                    Ok(o) => {
                        let now = Instant::now();
                        if self.last_obs.as_ref().is_some_and(|last| last.fps != o.fps) {
                            self.render_history.0.clear();
                        }
                        scan.render_window = self.render_history.push(now, o.render);
                        if !o.streaming || o.reconnecting || self.history.back().is_some_and(|(_, s)|
                            o.stream.total < s.total || o.stream.bytes < s.bytes || o.stream.skipped < s.skipped) {
                            self.history.clear();
                        }
                        if o.streaming && !o.reconnecting {
                            self.history.push_back((now, o.stream));
                            while self.history.len() > 2
                                && now - self.history[1].0 >= Duration::from_secs(60)
                            {
                                self.history.pop_front();
                            }
                        }
                        if let (Some(first), Some(last)) =
                            (self.history.front(), self.history.back())
                        {
                            scan.stream_window = Some((
                                (last.0 - first.0).as_secs_f64(),
                                last.1.skipped.saturating_sub(first.1.skipped),
                                last.1.total.saturating_sub(first.1.total),
                                last.1.bytes.saturating_sub(first.1.bytes),
                            ));
                        }
                        self.last_obs = Some(o.clone());
                        scan.obs = Some(Ok(o));
                    }
                    Err(e) => {
                        self.obs = None; // connect again next time
                        self.render_history.0.clear();
                        scan.obs = Some(Err(e));
                    }
                }
            }
        }
        let target = self
            .config
            .obs
            .as_ref()
            .map_or("224.0.0.251:5353".to_owned(), |(h, p)| format!("{h}:{p}"));
        scan.link = link(&target);
        // Missing, the rule is looked for again now and then: after an install or an update the
        // supervisor asks for it while this runs (mypresenter-start).
        if cfg!(windows) && !self.firewall.load(Relaxed)
            && self.firewall_looked.is_none_or(|t| t.elapsed() >= Duration::from_secs(30)) {
            self.firewall_looked = Some(Instant::now());
            self.firewall.store(crate::system::ndi_firewall(), Relaxed);
        }
        scan.firewall = cfg!(windows).then(|| self.firewall.load(Relaxed));
        scan.laptop = !crate::laptop::input().status().code.is_empty();
        scan.cameras = crate::cameras::silent();
        scan.receivers = self.outputs.lock().expect("outputs").clone();
        // Inspect the latest frame after any slow network calls.
        scan.booth = self.probe.latest();
        self.scan = scan;
        self.expire_preview_proofs();
        (self.found, self.not_checked) = check(&self.scan);
        self.checked_ms = now_ms();
        // fixes resolve against the new findings
        let open: Vec<String> = self.found.iter().map(|f| f.finding.id.clone()).collect();
        let session = self.obs_session;
        // shortcut: a new OBS connection counts as OBS having started again; a dropped network link
        // that reconnects ends the wait too early. Upgrade if obs-websocket ever reports OBS's uptime.
        self.applied.retain(|id, a| match a.state {
            FixState::Fixed => !open.contains(id), // it came back: open again
            FixState::Restart if a.obs_session != 0 && a.obs_session != session => {
                a.state = FixState::Fixed; // OBS started again with it; if it is still open, it shows open
                !open.contains(id)
            }
            FixState::Restart | FixState::Open => true, // Open: ran just now, resolved after this read
            FixState::Waiting => self.found.iter().any(|f| f.finding == a.finding && f.fix == a.fix),
            FixState::Failed => open.contains(id),
        });
    }

    /// One poll: read, then run the approved fixes that waited and may run now.
    pub fn poll(&mut self, full: bool) {
        self.read(full);
        // A quick poll reuses the last profile and NDI list. Refresh them when
        // OBS stops sending, before taking an approval off the waiting list.
        if !full && self.applied.values().any(|a| {
            a.state == FixState::Waiting
                && a.finding.app() == App::Obs
                && a.fix.as_ref().is_some_and(|f| self.blocked(f).is_none())
        }) {
            self.read(true);
        }
        let ready: Vec<String> = self
            .applied
            .iter()
            .filter(|(_, a)| {
                a.state == FixState::Waiting
                    && a.fix.as_ref().is_some_and(|f| self.blocked(f).is_none())
            })
            .map(|(id, _)| id.clone())
            .collect();
        if !ready.is_empty() {
            for id in &ready {
                self.run(id);
            }
            self.read(true);
            self.resolve(&ready);
        }
    }

    /// Why a fix must wait now, if it must.
    fn blocked(&self, fix: &Fix) -> Option<String> {
        if self.probe.is_live() { return Some("myPresenter is live".into()); }
        match fix {
            Fix::ObsVideo { .. } | Fix::ObsParams { .. } | Fix::ObsInputs(_) => match &self.scan.obs {
                Some(Ok(o)) if o.streaming || o.reconnecting || o.recording => {
                    Some("OBS is streaming or recording".into())
                }
                Some(Ok(_)) => None,
                _ => Some("OBS cannot be reached".into()),
            },
            Fix::VmixSource(inputs) => match &self.scan.vmix {
                Some(Ok(v)) => inputs
                    .iter()
                    .any(|(key, _, _)| v.on_air(key))
                    .then(|| "the vMix input is on air".into()),
                _ => Some("vMix cannot be reached".into()),
            },
            // the firewall too: UAC's secure desktop covers every monitor, the projectors included
            Fix::Screens(_) | Fix::Rate(_) | Fix::Firewall => None,
        }
    }

    /// Fixes the operator approved: `ids`, and with `all_safe` every safe automatic one. Each runs
    /// now or waits; those that ran are checked again at once.
    pub fn apply(&mut self, fixes: &pb::ApplyFixes) {
        let mut ids: Vec<String> = fixes.ids.clone();
        if fixes.all_safe {
            let safe: Vec<String> = self
                .found
                .iter()
                .filter(|f| f.finding.safe && !ids.contains(&f.finding.id))
                .map(|f| f.finding.id.clone())
                .collect();
            ids.extend(safe);
        }
        let mut ran = Vec::new();
        let mut seen = std::collections::HashSet::new();
        for id in ids {
            if !seen.insert(id.clone()) {
                continue;
            }
            let Some(f) = self.found.iter().find(|f| f.finding.id == id) else {
                continue; // already gone
            };
            let Some(fix) = f.fix.clone() else {
                continue; // manual
            };
            self.applied.insert(
                id.clone(),
                Applied {
                    state: FixState::Waiting,
                    note: String::new(),
                    at: 0,
                    undo: None,
                    fix: Some(fix.clone()),
                    finding: f.finding.clone(),
                    obs_session: 0,
                },
            );
            match self.blocked(&fix) {
                Some(why) => {
                    self.applied.get_mut(&id).expect("applied").note = why;
                    self.log(&format!("approved {id}: waits"));
                }
                None => {
                    self.run(&id);
                    ran.push(id);
                }
            }
        }
        if !ran.is_empty() {
            self.read(true);
            self.resolve(&ran);
        }
    }

    /// Runs one approved fix now; its state says what happened (Waiting when OBS refused).
    fn run(&mut self, id: &str) {
        let Some(fix) = self.applied.get(id).and_then(|a| a.fix.clone()) else {
            return;
        };
        let result = self.execute(&fix);
        let a = self.applied.get_mut(id).expect("applied");
        a.at = now_ms();
        match result {
            Ok(undo) => {
                let line =
                    format!("applied {id} (approved by the operator): {fix:?}; earlier: {undo:?}");
                a.undo = undo;
                a.state = FixState::Open; // resolved after the next read
                a.note.clear();
                if fix.needs_restart() && matches!(fix, Fix::ObsParams { .. }) {
                    a.obs_session = self.obs_session;
                }
                self.log(&line);
            }
            Err((wait, why)) => {
                a.state = if wait {
                    FixState::Waiting
                } else {
                    FixState::Failed
                };
                a.note = why.clone();
                self.log(&format!(
                    "{} {id}: {why}",
                    if wait { "waits" } else { "failed" }
                ));
            }
        }
    }

    /// After a read: fixed, still there (failed or waiting for a restart).
    fn resolve(&mut self, ids: &[String]) {
        for id in ids {
            let still = self.found.iter().any(|f| f.finding.id == *id);
            let Some(a) = self.applied.get_mut(id) else {
                continue;
            };
            if a.state != FixState::Open {
                continue; // waiting or failed already
            }
            let restart = a.fix.as_ref().is_some_and(Fix::needs_restart);
            a.state = match (still, restart) {
                (_, true) => FixState::Restart, // a read cannot see it until the app starts again
                (false, false) => FixState::Fixed,
                (true, false) => {
                    a.note = "the check still finds it after the change".into();
                    FixState::Failed
                }
            };
        }
    }

    /// Puts back the value a fix replaced.
    pub fn undo(&mut self, id: &str) -> Result<(), String> {
        let undo = self
            .applied
            .get(id)
            .and_then(|a| a.undo.clone())
            .ok_or_else(|| format!("{id}: nothing to undo"))?;
        if let Some(why) = self.blocked(&undo) {
            return Err(format!("{id}: not now, {why}"));
        }
        self.execute(&undo).map_err(|(_, why)| why)?;
        self.applied.remove(id);
        self.log(&format!("undone {id}: {undo:?}"));
        self.read(true);
        Ok(())
    }

    /// Does it. Ok: the fix that undoes it, when the earlier value could be read. Err: (OBS refused
    /// while it sends: wait and try again, why).
    fn execute(&mut self, fix: &Fix) -> Result<Option<Fix>, (bool, String)> {
        let obs_err = |e: ObsError| (e.code == OUTPUT_RUNNING, e.comment);
        let obs = self.obs.as_mut().ok_or_else(|| (true, "OBS cannot be reached".to_owned()));
        match fix {
            Fix::ObsVideo { from, to } => {
                let c = obs?;
                let old = c.read("GetVideoSettings", Value::Null).map_err(obs_err)?;
                if old["fpsNumerator"] != from.0 || old["fpsDenominator"] != from.1 {
                    return Err((false, "OBS frame rate changed. Check again.".into()));
                }
                c.write(
                    "SetVideoSettings",
                    json!({"fpsNumerator": to.0, "fpsDenominator": to.1}),
                    &self.probe,
                ).map_err(obs_err)?;
                Ok(Some(Fix::ObsVideo { from: *to, to: *from }))
            }
            Fix::ObsParams { params, reset } => {
                let c = obs?;
                let mut old = Vec::new();
                for (cat, name, expected, value) in params {
                    let r = c
                        .read(
                            "GetProfileParameter",
                            json!({"parameterCategory": cat, "parameterName": name}),
                        )
                        .map_err(obs_err)?;
                    let was = r["parameterValue"]
                        .as_str()
                        .or(r["defaultParameterValue"].as_str())
                        .unwrap_or("");
                    if was != expected {
                        return Err((false, "OBS profile changed. Check again.".into()));
                    }
                    old.push((cat.clone(), name.clone(), value.clone(), was.to_owned()));
                }
                for (cat, name, _, value) in params {
                    c.write("SetProfileParameter", json!({"parameterCategory": cat, "parameterName": name, "parameterValue": value}), &self.probe)
                        .map_err(obs_err)?;
                }
                if *reset {
                    // OBS reads colour settings when it resets its video: the same frame rate, reset
                    let v = c.read("GetVideoSettings", Value::Null).map_err(obs_err)?;
                    c.write("SetVideoSettings", json!({"fpsNumerator": v["fpsNumerator"], "fpsDenominator": v["fpsDenominator"]}), &self.probe)
                        .map_err(obs_err)?;
                }
                Ok(Some(Fix::ObsParams {
                    params: old,
                    reset: *reset,
                }))
            }
            Fix::ObsInputs(list) => {
                let c = obs?;
                let mut old = Vec::new();
                for change in list {
                    let response = c
                        .read("GetInputSettings", json!({"inputName": change.input}))
                        .map_err(obs_err)?;
                    let now = &response["inputSettings"];
                    if response["inputKind"] != "ndi_source"
                        || now["ndi_source_name"] != change.source
                        || input_values(now, &change.to) != change.from
                    {
                        return Err((false, "OBS input changed. Check again.".into()));
                    }
                    old.push(ObsInputChange {
                        input: change.input.clone(),
                        source: change.to["ndi_source_name"].as_str().unwrap_or(&change.source).to_owned(),
                        from: change.to.clone(),
                        to: change.from.clone(),
                    });
                }
                for change in list {
                    c.write(
                        "SetInputSettings",
                        json!({"inputName": change.input, "inputSettings": change.to, "overlay": true}),
                        &self.probe,
                    )
                    .map_err(obs_err)?;
                }
                Ok(Some(Fix::ObsInputs(old)))
            }
            Fix::VmixSource(inputs) => {
                let url = self
                    .vmix_base
                    .clone()
                    .ok_or((true, "vMix cannot be reached".to_owned()))?;
                let mut old = Vec::new();
                for (key, previous, source) in inputs {
                    // A switch or a preset reload may have happened since the
                    // last background poll. Never redirect a replacement input.
                    let now = vmix_get(&url)
                        .and_then(|xml| parse_vmix(&xml))
                        .map_err(|e| (true, format!("vMix: {e}")))?;
                    let current = now
                        .inputs
                        .iter()
                        .find(|i| i.key == *key && i.kind.eq_ignore_ascii_case("NDI"));
                    let Some(input) =
                        current.filter(|i| i.title == *previous || i.title == *source)
                    else {
                        return Err((false, "vMix input changed. Check again.".into()));
                    };
                    if input.title == *source {
                        continue;
                    }
                    if self.probe.is_live() {
                        return Err((true, "myPresenter is live".into()));
                    }
                    if now.on_air(key) {
                        return Err((true, "the vMix input is on air".into()));
                    }
                    vmix_get(&format!(
                        "{url}/?Function=NDISelectSourceByName&Input={}&Value={}",
                        query(key),
                        query(source)
                    ))
                    .map_err(|e| (false, format!("vMix: {e}")))?;
                    old.push((key.clone(), source.clone(), previous.clone()));
                }
                Ok((!old.is_empty()).then_some(Fix::VmixSource(old)))
            }
            Fix::Screens(changes) => {
                let mut settings = self.our_settings()?;
                if settings.screens.is_empty() {
                    // the library's screens (imported from ProPresenter) become this computer's
                    settings.screens = crate::settings::Settings {
                        screens: self.own.screens.clone(),
                        ..Default::default()
                    }
                    .to_pb(false)
                    .screens;
                }
                let mut old = Vec::new();
                for (id, set) in changes {
                    let Some(s) = settings.screens.iter_mut().find(|s| s.id == *id) else {
                        return Err((false, format!("no screen {id}")));
                    };
                    let ScreenSet::Alpha(on) = *set;
                    old.push((id.clone(), ScreenSet::Alpha(s.alpha)));
                    s.alpha = on;
                }
                self.ask_core(api::Command::SetSettings {
                    settings,
                    local: true,
                })?;
                // the core answers once the outputs are set up again: the check at once sees it
                for (id, ScreenSet::Alpha(on)) in changes {
                    for s in self.own.screens.iter_mut().filter(|s| s.id == *id) {
                        s.alpha = *on;
                    }
                }
                Ok(Some(Fix::Screens(old)))
            }
            Fix::Rate(rate) => {
                let mut settings = self.our_settings()?;
                let old = std::mem::replace(&mut settings.frame_rate, rate.clone());
                self.ask_core(api::Command::SetSettings {
                    settings,
                    local: true,
                })?;
                // the core answers once the master clock runs at it
                if let Ok(r) = rate.parse::<crate::rate::FrameRate>() {
                    let (num, den) = r.ratio();
                    self.own.rate = (num as u32, den as u32);
                }
                Ok(Some(Fix::Rate(old)))
            }
            Fix::Firewall => {
                // waits for the prompt's answer; declined: "not allowed (Windows error 1223)"
                let added = crate::system::allow_ndi();
                self.firewall.store(crate::system::ndi_firewall(), Relaxed);
                added.map(|()| None).map_err(|e| (false, e))
            }
        }
    }

    /// Asks the core's command queue, as any client would; waits up to 5 s.
    fn ask_core(&self, command: api::Command) -> Result<api::Answer, (bool, String)> {
        let core = self
            .core
            .as_ref()
            .ok_or((false, "the core is not reachable".to_owned()))?;
        let (reply, mut answer) = api::reply_channel();
        core.send((command, reply))
            .map_err(|_| (false, "the core is not reachable".to_owned()))?;
        let until = Instant::now() + Duration::from_secs(5);
        loop {
            if let Some(a) = api::poll_reply(&mut answer) {
                return a.map_err(|e| (false, e.message));
            }
            if Instant::now() > until {
                return Err((false, "the core did not answer".into()));
            }
            std::thread::sleep(Duration::from_millis(20));
        }
    }

    /// This computer's settings as the core has them.
    fn our_settings(&self) -> Result<pb::Settings, (bool, String)> {
        match self.ask_core(api::Command::GetSetup { local: true })? {
            _ if self.probe.is_live() => Err((true, "myPresenter is live".into())),
            api::Answer::Setup(info) => Ok(info.settings.unwrap_or_default()),
            _ => Err((false, "the core sent no settings".into())),
        }
    }

    fn log(&self, line: &str) {
        println!("health: {line}");
        if let Some(path) = &self.log {
            use std::io::Write;
            let stamp = now_ms() / 1000;
            if let Ok(mut f) = std::fs::OpenOptions::new()
                .create(true)
                .append(true)
                .open(path)
            {
                let _ = writeln!(f, "{stamp} {line}");
            }
        }
    }

    /// The report: open findings with their fix states, most severe first, then the fixed ones.
    pub fn report(&self) -> pb::HealthReport {
        let mut findings: Vec<pb::HealthFinding> = self
            .found
            .iter()
            .map(|f| {
                let mut x = f.finding.clone();
                if let Some(a) = self.applied.get(&x.id) {
                    x.set_state(if a.state == FixState::Fixed {
                        FixState::Open
                    } else {
                        a.state
                    });
                    x.note = a.note.clone();
                    x.undo = a.undo.is_some();
                    x.applied_ms = a.at;
                }
                x
            })
            .collect();
        // a fix that needs OBS to start again: the read already sees the saved value, the problem lasts
        for (id, a) in &self.applied {
            if !findings.iter().any(|f| f.id == *id)
                && matches!(
                    a.state,
                    FixState::Restart | FixState::Waiting | FixState::Fixed
                )
            {
                let mut x = a.finding.clone();
                x.set_state(a.state);
                x.note = a.note.clone();
                x.undo = a.undo.is_some();
                x.applied_ms = a.at;
                findings.push(x);
            }
        }
        findings.sort_by(|a, b| {
            (
                a.state() == FixState::Fixed,
                !a.critical,
                std::cmp::Reverse(a.weight),
                &a.id,
            )
                .cmp(&(
                    b.state() == FixState::Fixed,
                    !b.critical,
                    std::cmp::Reverse(b.weight),
                    &b.id,
                ))
        });
        let (score, level) = score(&findings);
        let source = |app: App, set_up: bool, reachable: bool, version: String, problem: String| {
            let mut src = pb::StudioSource {
                app: app.into(),
                set_up,
                reachable,
                version,
                problem,
                ..Default::default()
            };
            let rate = match app {
                App::Mypresenter => Some(self.scan.own.rate),
                App::Vmix => self.scan.vmix_format.map(|f| f.rate),
                App::Obs if !set_up => self.scan.saved_obs.as_ref().map(|o| o.fps),
                App::Obs if reachable => self.scan.obs.as_ref().and_then(|o| o.as_ref().ok()).map(|o| o.fps),
                _ => None,
            };
            if let Some((num, den)) = rate.filter(|&(num, den)| num > 0 && den > 0) {
                src.fps_numerator = num;
                src.fps_denominator = den;
                src.saved_rate = app == App::Vmix || (app == App::Obs && !set_up);
            }
            // Report only current API reads. A saved profile proves no live state.
            let ours = |name: &str| matches!(screen_for(&self.scan.own, name), Some((_, Match::Ours)));
            if app == App::Obs && let Some(Ok(o)) = &self.scan.obs {
                src.streaming = Some(o.streaming);
                src.recording = Some(o.recording);
                src.recording_paused = o.paused;
                src.reconnecting = o.reconnecting;
                src.observed_at_ms = o.observed;
                src.paths = signals::paths(&self.scan, app);
                self.preview_proofs(&mut src.paths);
                src.program = o.program.clone();
                src.presenter_active = o.ndi.iter().filter(|i| ours(i.source())).map(|i| i.active).reduce(|a, b| a || b);
                if o.streaming && !o.reconnecting {
                    src.congestion_percent = (o.stream.congestion.clamp(0., 1.) * 100.).round() as u32;
                    if let Some((seconds, skipped, _, bytes)) = self.scan.stream_window.filter(|w| w.0 >= 1.0) {
                        src.stream_seconds = seconds.round() as u32;
                        src.stream_skipped = skipped.min(u32::MAX as u64) as u32;
                        src.stream_kbps = (bytes as f64 * 0.008 / seconds).round() as u32;
                    }
                }
            }
            if app == App::Vmix && let Some(Ok(v)) = &self.scan.vmix {
                src.observed_at_ms = v.observed;
                src.paths = signals::paths(&self.scan, app);
                src.streaming = v.streaming;
                src.recording = v.recording;
                if let Some(input) = v.inputs.iter().find(|i| i.number == v.active && v.active > 0) {
                    src.program = input.title.chars().take(120).collect();
                    src.presenter_active = v.inputs.iter()
                        .filter(|i| i.kind.eq_ignore_ascii_case("NDI") && !i.key.is_empty() && ours(&i.title))
                        .map(|i| v.on_air(&i.key)).reduce(|a, b| a || b);
                }
            }
            if app == App::Obs && reachable && let Some(r) = self.scan.render_window {
                src.render_seconds = r.seconds;
                src.render_frames = r.frames;
                src.render_missed = r.missed;
            }
            src
        };
        let mut sources = vec![source(
            App::Mypresenter,
            true,
            true,
            String::new(),
            String::new(),
        )];
        let state = |r: &Option<Result<String, String>>| match r {
            None => (false, false, String::new(), String::new()),
            Some(Ok(v)) => (true, true, v.clone(), String::new()),
            Some(Err(e)) => (true, false, String::new(), e.clone()),
        };
        let (s, r, v, p) = state(&self.scan.vmix.as_ref().map(|v| {
            v.as_ref()
                .map(|v| format!("vMix {}", v.version))
                .map_err(Clone::clone)
        }));
        sources.push(source(App::Vmix, s, r, v, p));
        let (s, r, v, p) = state(&self.scan.obs.as_ref().map(|o| {
            o.as_ref()
                .map(|o| format!("OBS {}, obs-websocket {}", o.version, o.websocket))
                .map_err(Clone::clone)
        }));
        if let Some(profile) = self.scan.saved_obs.as_ref().filter(|_| !s) {
            sources.push(source(
                App::Obs,
                false,
                false,
                fps_text(profile.fps),
                String::new(),
            ));
        } else {
            sources.push(source(App::Obs, s, r, v, p));
        }
        if let Some(l) = &self.scan.link {
            let speed = l.mbps.map_or(String::new(), |m| format!(" {m} Mbit/s"));
            sources.push(source(
                App::Network,
                true,
                true,
                format!("{}{speed}", l.name),
                String::new(),
            ));
        }
        pb::HealthReport {
            backup: None,
            score,
            level: if self.checked_ms == 0 {
                pb::HealthLevel::Unspecified
            } else {
                level
            }
            .into(),
            findings,
            checked_ms: self.checked_ms,
            booth: self.scan.booth.clone(),
            sources,
            not_checked: self.not_checked.clone(),
        }
    }
}

/// What the thread is asked; replies carry the report.
pub enum Msg {
    TestSignal { screen_id: String, reply: api::Reply },
    Get {
        recheck: bool,
        program_return: bool,
        reply: api::Reply,
    },
    Apply {
        fixes: pb::ApplyFixes,
        reply: api::Reply,
    },
    Undo {
        id: String,
        reply: api::Reply,
    },
    Config(Config),
    /// Our side changed while running (frame rate, outputs, looks): checked again at once.
    Own(Own),
}

/// Starts the health thread; it publishes HealthReport events through `api` when the report changes.
pub fn spawn(
    config: Config,
    own: Own,
    outputs: Outputs,
    probe: crate::diagnostics::Probe,
    firewall: Arc<AtomicBool>,
    api: Option<api::Api>,
    core: mpsc::Sender<(api::Command, api::Reply)>,
) -> mpsc::Sender<Msg> {
    let (tx, rx) = mpsc::channel::<Msg>();
    let started = std::thread::Builder::new()
        .name("studio".into())
        .spawn(move || {
            crate::system::awaited_thread();
            let mut studio = Studio::new(config, own, outputs, Some(core));
            studio.probe = probe;
            studio.firewall = firewall;
            studio.log = Some(crate::settings::data_dir().join("health.log"));
            let mut next = Instant::now();
            let mut published: Option<pb::HealthReport> = None;
            loop {
                let mut capture = false;
                let answer = match rx.recv_timeout(next.saturating_duration_since(Instant::now())) {
                    Err(mpsc::RecvTimeoutError::Timeout) => {
                        studio.poll(false);
                        next = Instant::now() + POLL;
                        None
                    }
                    Err(mpsc::RecvTimeoutError::Disconnected) => break,
                    Ok(Msg::TestSignal { screen_id, reply }) => {
                        let result = studio.test_signal(screen_id);
                        Some((reply, result))
                    }
                    Ok(Msg::Get { recheck, program_return, reply }) => {
                        capture = program_return;
                        if recheck {
                            // the set-obs-password workflow may have stored it since the start
                            let mut c = studio.config.clone();
                            c.obs_password = crate::secrets::obs_password().or(c.obs_password);
                            if c.vmix.is_some() {
                                c.vmix_settings = vmix_settings_file().or(c.vmix_settings);
                            }
                            studio.set_config(c);
                        }
                        if recheck || studio.checked_ms == 0 {
                            studio.poll(true);
                        }
                        Some((reply, Ok(())))
                    }
                    Ok(Msg::Apply { fixes, reply }) => {
                        studio.apply(&fixes);
                        Some((reply, Ok(())))
                    }
                    Ok(Msg::Undo { id, reply }) => {
                        let r = studio.undo(&id);
                        Some((reply, r))
                    }
                    Ok(Msg::Config(c)) => {
                        studio.set_config(c);
                        studio.poll(true);
                        None
                    }
                    Ok(Msg::Own(own)) => {
                        studio.own = own;
                        studio.poll(true);
                        None
                    }
                };
                let mut report = studio.report();
                if std::env::var_os("MP_BOOTH_SYNC").is_some() {
                    report.backup = crate::backup::progress(&crate::settings::data_dir().join("sync"));
                }
                if let Some((reply, result)) = answer {
                    let mut private = report.clone();
                    if capture { studio.program_return(&mut private); }
                    let _ = reply.send(
                        result
                            .map(|()| api::Answer::Health(private))
                            .map_err(|e| api::library::error(pb::ErrorCode::Rejected, e)),
                    );
                }
                let same = published.as_ref().is_some_and(|p| {
                    pb::HealthReport {
                        checked_ms: report.checked_ms,
                        ..p.clone()
                    } == report
                });
                if !same {
                    if let Some(api) = &api {
                        api.event(pb::event::Kind::Health(report.clone()));
                    }
                    published = Some(report);
                }
            }
        });
    if let Err(e) = started {
        eprintln!("system health not started: {e}");
    }
    tx
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn preserve_lowest_latency_only_when_ndi_audio_is_explicitly_off() {
        let mut src = NdiSource { settings: json!({"latency": 2}), ..Default::default() };
        assert!(!src.unbuffered_video_only());
        src.settings["ndi_audio"] = json!(true);
        assert!(!src.unbuffered_video_only());
        src.settings["ndi_audio"] = json!(false);
        assert!(src.unbuffered_video_only());
        src.settings["latency"] = json!(1);
        assert!(!src.unbuffered_video_only());
    }

    #[test]
    fn vmix_thirty_preserves_a_live_ndi_layer_even_when_nested_and_reordered() {
        let mut v = parse_vmix(
            r#"<vmix><inputs>
          <input number="1" key="full" type="Colour"><overlay index="0" key="duo" /></input>
          <input number="2" key="duo" type="Colour"><overlay index="1" key="words" /></input>
          <input number="4" key="words" type="NDI" title="NDI PC (myPresenter Screen)"/>
          <input number="3" key="standby" type="Colour" title="NDI Monitor"/>
          </inputs><active>1</active></vmix>"#,
        )
        .unwrap();
        assert_eq!(v.inputs[2].title, "PC (myPresenter Screen)");
        assert_eq!(v.inputs[3].title, "NDI Monitor");
        assert!(v.on_air("words"));
        v.active = 3;
        assert!(!v.on_air("words"));
        v.overlays.push(1);
        assert!(v.on_air("words"));
        v.inputs[1].layers = vec!["full".into()];
        assert!(!v.on_air("words"));
    }

    #[test]
    fn remote_vmix_never_uses_the_booth_settings_file_as_its_clock() {
        assert!(local_vmix("http://localhost:8088/api"));
        assert!(local_vmix("http://127.0.0.1:8088/api"));
        assert!(local_vmix("http://[::1]:8088/api"));
        assert!(!local_vmix("http://localhost.remote.invalid:8088/api"));
        assert!(!local_vmix("http://example.invalid:8088/api?name=localhost"));
    }

    #[test]
    fn obs_render_history_uses_recent_deltas_and_recovers_from_rollover_and_missing_samples() {
        let mut history = RenderHistory::default();
        let start = Instant::now();
        let at = |s| start + Duration::from_secs(s);
        for i in 0..20 {
            assert_eq!(history.push(at(i), Some((90 + i, 5000 + 60*i))), None);
        }
        let recent = RenderWindow { seconds: 20, missed: 20, frames: 1200 };
        for _ in 0..100 {
            assert_eq!(history.push(at(20), Some((110, 6200))), Some(recent));
        }
        assert_eq!(history.0.len(), 21);
        for i in 21..=80 {
            history.push(at(i), Some((110, 5000 + 60*i)));
        }
        assert_eq!(history.push(at(80), Some((110, 9800))),
            Some(RenderWindow { seconds: 60, missed: 0, frames: 3600 }));
        assert_eq!(history.push(at(81), Some((1, 20))), None);
        assert_eq!(history.push(at(82), None), None);
        assert_eq!(history.push(at(83), Some((0, 99))), None);
        assert_eq!(history.push(at(103), Some((5, 1299))), None);
        assert_eq!(history.push(at(108), Some((60, 59))), None);
        assert!(history.0.is_empty());
    }

    #[test]
    fn a_library_from_a_backup_is_reported_with_its_time() {
        let mut studio = Studio::new(Config::default(), Own::default(), Default::default(), None);
        let reported = |studio: &Studio| check(&studio.scan).0.into_iter()
            .find(|f| f.finding.id == "library_restored").map(|f| (f.finding.critical, f.finding.actual));
        assert_eq!(reported(&studio), None);
        studio.scan.own.library = LibraryStart { restored: Some(1_000), backup_failed: true };
        assert_eq!(reported(&studio), Some((true, "1000000".into())));
        assert!(check(&studio.scan).0.iter().any(|f| f.finding.id == "library_backup_failed" && !f.finding.critical));
    }

    #[test]
    fn sound_that_goes_nowhere_is_reported_and_an_output_turned_off_is_not() {
        let mut studio = Studio::new(Config::default(), Own::default(), Default::default(), None);
        let mut reported = |sink: pb::AudioSink| {
            let mut booth = pb::BoothHealth::default();
            booth.set_audio(sink);
            studio.scan.booth = Some(booth);
            check(&studio.scan).0.into_iter().find(|f| f.finding.kind() == Check::AudioSink)
                .map(|f| (f.finding.id, f.finding.critical, f.finding.weight))
        };
        assert_eq!(reported(pb::AudioSink::Disabled), None);
        assert_eq!(reported(pb::AudioSink::Unheard), Some(("audio_unheard".into(), false, 10)));
    }

    #[test]
    fn the_firewall_rule_is_offered_only_when_missing_and_something_connects_in() {
        let mut studio = Studio::new(Config::default(), Own::default(), Default::default(), None);
        let offered = |studio: &Studio| check(&studio.scan).0.into_iter().find(|f| f.finding.id == "firewall")
            .map(|f| (f.finding.critical, f.finding.safe, f.fix));
        let screen = |output: &str| Screen { id: "b".into(), output: output.into(), ..Default::default() };
        studio.scan.own.screens = vec![screen("display:Projector")];
        studio.scan.firewall = Some(false);
        assert_eq!(offered(&studio), None, "nothing connects in");
        studio.scan.laptop = true;
        assert_eq!(offered(&studio), Some((false, false, Some(Fix::Firewall))), "a guest laptop on this network");
        studio.scan.laptop = false;
        studio.scan.own.screens.push(screen("ndi:Broadcast"));
        assert!(offered(&studio).is_some(), "an NDI receiver on another computer");
        studio.scan.firewall = Some(true);
        assert_eq!(offered(&studio), None, "the rule is there");
        studio.scan.firewall = None;
        assert_eq!(offered(&studio), None, "not Windows");
        studio.probe.set_live(true);
        assert!(studio.blocked(&Fix::Firewall).is_some(), "UAC would cover the projectors");
        studio.probe.set_live(false);
        assert_eq!(studio.blocked(&Fix::Firewall), None);
    }

    #[test]
    fn obs_render_loss_matters_while_off_stream_but_a_saved_profile_cannot_report_it() {
        let mut studio = Studio::new(Config::default(), Own::default(), Default::default(), None);
        let obs = Obs { fps: (60000, 1001), ..Default::default() };
        studio.scan.own.rate = (60, 1);
        studio.scan.obs = Some(Ok(obs.clone()));
        studio.scan.render_window = Some(RenderWindow { seconds: 60, missed: 36, frames: 3600 });
        let lag = |scan: &Scan| check(scan).0.into_iter().find(|f| f.finding.kind() == Check::ObsRenderLag);
        assert!(lag(&studio.scan).is_none());
        studio.scan.render_window.as_mut().unwrap().missed = 37;
        let finding = lag(&studio.scan).unwrap();
        assert_eq!(finding.finding.actual, "1.03");
        assert!(finding.fix.is_none());
        assert!(!check(&studio.scan).0.iter().any(|f| f.finding.kind() == Check::SkippedFrames));
        let sources = studio.report().sources;
        let source = sources.iter().find(|s| s.app() == App::Obs).unwrap();
        assert_eq!((source.fps_numerator, source.fps_denominator, source.saved_rate), (60000, 1001, false));
        assert_eq!((source.render_seconds, source.render_missed, source.render_frames), (60, 37, 3600));
        studio.scan.saved_obs = Some(obs);
        studio.scan.obs = None;
        assert!(lag(&studio.scan).is_none());
        let sources = studio.report().sources;
        let source = sources.iter().find(|s| s.app() == App::Obs).unwrap();
        assert!(source.saved_rate);
        assert_eq!(source.render_seconds, 0);
        assert_eq!(source.version, "59.94");
        assert!(check(&studio.scan).0.iter().any(|f| f.finding.id == "frame_rate.obs_profile"));
    }

    #[test]
    fn names_and_numbers() {
        assert_eq!(fps_text((30000, 1001)), "29.97");
        assert_eq!(fps_text((30, 1)), "30");
        assert_eq!(fps_text((60000, 1001)), "59.94");
        assert_eq!(youtube_kbps(1080, 30.0, "obs_x264"), (5000, 14000));
        assert_eq!(
            youtube_kbps(1080, 59.94, "obs_nvenc_h264_tex"),
            (6000, 17000)
        );
        assert_eq!(youtube_kbps(1080, 60.0, "obs_nvenc_av1_tex"), (4000, 12000));
        assert_eq!(youtube_kbps(1440, 30.0, "ffmpeg_hevc_nvenc"), (5000, 20000));
        assert_eq!(nvidia_driver("33.0.3"), "570");
        assert_eq!(nvidia_driver("30.2.3"), "531.61");
        assert_eq!(
            query("DESKTOP-1 (myPresenter Screen)"),
            "DESKTOP-1%20%28myPresenter%20Screen%29"
        );
        let xml = r#"<vmix><version>28.0.0.42</version><inputs><input key="k1" number="1" type="NDI" title="PC (myPresenter Screen)">PC (myPresenter Screen)</input><input key="k2" number="2" type="Colour" title="Black">Black</input></inputs><overlays><overlay number="1">2</overlay><overlay number="2" /></overlays><preview>2</preview><active>1</active></vmix>"#;
        // the church PC's vMix 30.0.0.42 user.config (pc-run 2026-12-11): 30 fps, 1920x1080, 48 kHz
        let settings = r#"<configuration><userSettings><vMix.My.MySettings>
            <setting name="OutputSize" serializeAs="String"><value>1920x1080</value></setting>
            <setting name="DeckLinkFrameRate" serializeAs="String"><value>333667</value></setting>
            <setting name="FrameRate" serializeAs="String"><value>333333</value></setting>
            <setting name="VirtualFrameRate" serializeAs="String"><value>333667</value></setting>
            <setting name="SampleRate" serializeAs="String"><value>48000</value></setting>
            </vMix.My.MySettings></userSettings></configuration>"#;
        assert_eq!(
            parse_vmix_settings(settings),
            Some(VmixFormat {
                rate: (30, 1),
                size: (1920, 1080),
                sample_rate: 48000
            })
        );
        assert_eq!(snap((10_000_000, 333667)), (30000, 1001));
        // vMix saved both tick counts for 60p at the booth. The unused
        // DeckLink output in the same file was still set to 29.97.
        for (ticks, rate) in [
            ("166666", (60, 1)),
            ("166667", (60, 1)),
            ("166833", (60000, 1001)),
        ] {
            let profile = settings.replace("333333", ticks);
            assert_eq!(parse_vmix_settings(&profile).unwrap().rate, rate);
        }
        let v = parse_vmix(xml).unwrap();
        assert_eq!(
            (
                v.version.as_str(),
                v.inputs.len(),
                v.active,
                v.overlays.clone()
            ),
            ("28.0.0.42", 2, 1, vec![2])
        );
        assert_eq!(
            (v.inputs[0].kind.as_str(), v.inputs[0].title.as_str()),
            ("NDI", "PC (myPresenter Screen)")
        );
    }
}
