//! The core process: the master clock drives every screen of the church's configuration. Each frame
//! advances videos, renders each screen as its look says, and sends NDI screens as UYVA (alpha) or
//! UYVY. With --displays, display screens open a window on their monitor (matched by device id) and
//! present there; without it they render offscreen.
//! Autopilot for testing: the slides of one presentation advance every few seconds.
//!
//! Usage: mypresenter [--store library.db] [--import <ProPresenter folder>] [--library library.json]
//!   [--imports <dir for imported decks' pictures>]
//!        --presentation <name> [--rate 29.97|30|59.94|60]
//!        [--seconds 20] [--advance 4] [--ndi] [--displays] [--system-fonts] [--snapshots <dir>]
//!        [--stage-layout <name>]   (start every stage screen on this layout)
//!        [--previews]   (measuring: every screen and a Next as 640x360 previews, without a client)
//!        [--ui-previews]   (measuring: the previews the operator app asks for during a service)
//!        [--soak] [--report-every 300]   (cycle through every matching presentation; report each 300 s)
//!        [--settings settings.json] [--backup-dir <dir>] [--api 127.0.0.1:4710]
//!        [--audio-device <default, id, part of a name, or none> --audio-channels 1,2
//!        --audio-delay-ms 100] [--ndi-audio]
//! Per-computer settings (API address and token, where cue sound plays, backups) come from
//! %LOCALAPPDATA%\myPresenter\settings.json, written with defaults on first run; the flags above
//! override them for one run (the PC's test workflows pass their own settings file, so tests never
//! sound in the church or open the API to the network). Clients on other computers need the token.
//! --seconds 0 runs until closed; --advance 0 turns the autopilot off, leaving the show to API clients.
//! The library comes from the SQLite store (%LOCALAPPDATA%\myPresenter\library.db); --import fills
//! it from ProPresenter first; --library reads a JSON export instead (tests). The store is backed up
//! at start and at each local midnight, on its own thread.
//! --supervised: started by mypresenter-start (the installed program's supervisor), which closes this
//! process's standard input to ask it to quit (saves are written first). Installed copies update
//! through Velopack (core::update): checked and downloaded on any day, applied only by the operator's
//! ApplyUpdate (the window asks first while something is on air).
//! --hold <window>: where the supervisor keeps the last picture of each output (core::hold); --covered:
//! it shows them now, because the engine crashed.
//! Every text that enters passes through the spelling net (engine::spelling, data/spelling beside the
//! program, in the working folder's data/, or the per-computer folder): imports and every edit over the
//! API. Its corrections are recorded with each presentation and can be undone (docs/text/spelling.md).

use core::clock::FrameClock;
use core::cue::{Command, Cue};
use core::presets::card;
use core::rate::FrameRate;
use core::show::{self, Cache, Show};
use engine::model::{Library, Screen};
use renderer::{AlphaMode, Renderer};
use std::time::Instant;

#[path = "mypresenter/edits.rs"]
mod edits;

struct Target {
    screen: Screen,
    out: renderer::Output,
    /// Stable sender index across the NDI workers (core::ndi_out).
    ndi: Option<usize>,
    video_window: core::ndi_out::VideoWindow,
    omt: Option<core::omt_out::OmtOut>,
    omt_pool: Vec<std::sync::Arc<renderer::NetworkTexture>>,
    last_omt: Option<std::sync::Arc<renderer::NetworkTexture>>,
    omt_stale: bool,
    sdi: Option<core::sdi::SdiOut>,
    /// A display screen's window on its monitor (with --displays).
    win: Option<Win>,
    /// Mixer output whose block goes out with this screen's NDI video.
    audio: Option<usize>,
    /// What the screen drew last (None: something on it moves), and whether this frame draws it.
    drawn: Option<show::Drawn>,
    dirty: bool,
    opacity: f32,
    /// The last NDI frame, sent again while the screen does not change, and when that is due.
    last_ndi: Option<std::sync::Arc<Vec<u8>>>,
    cadence: core::ndi_out::Cadence,
    testing: bool,
    /// Frames in which the screen was drawn, for the report.
    drawn_frames: u64,
    /// What it shows now, kept while a browser draws a screen itself.
    frame: Option<show::Frame>,
}

/// A display output's window and the swapchain that presents to it, each output on a window thread
/// of its own (so one can be set up again while the others run). The swapchain is dropped first.
struct Win {
    /// Goes first: nothing stays on the monitor of an output that closes.
    held: Option<core::hold::Held>,
    display: Option<renderer::Display>,
    /// When the swapchain was last asked for.
    opened: Instant,
    windows: display::Outputs,
}

/// Read the output window's existing hot-plug state. Do not enumerate monitors,
/// change the route or send a Windows device path to remote operators.
fn display_link(t: &Target, open_windows: bool) -> Option<api::pb::DisplayLink> {
    if let Some(sdi) = &t.sdi {
        use {api::pb::SdiProblem as Pb, core::sdi::Problem};
        let link = sdi.link();
        let (width, height) = if link.signal.is_empty() { (0, 0) } else { (t.screen.width, t.screen.height) };
        let problem = match link.problem {
            None => Pb::Unspecified,
            Some(Problem::NotConnected) => Pb::NotConnected,
            Some(Problem::InUse) => Pb::InUse,
            Some(Problem::Format) => Pb::Format,
            Some(Problem::NoKey) => Pb::NoKey,
        };
        return Some(api::pb::DisplayLink {
            screen_id: t.screen.id.clone(), width, height, signal: link.signal, sdi_problem: problem.into(), window_failed: false,
        });
    }
    t.screen.output.strip_prefix("display:").filter(|_| open_windows)?;
    let window = t.win.as_ref().and_then(|win| {
        win.display.as_ref()?;
        win.windows.windows.first()?.as_ref()
    });
    let (width, height) = window.and_then(display::Window::size).unwrap_or_default();
    Some(api::pb::DisplayLink {
        screen_id: t.screen.id.clone(),
        width,
        height,
        window_failed: window.is_none(),
        ..Default::default()
    })
}

/// The NDI source name receivers see: "myPresenter Screen", never a ProPresenter feed's name.
fn sender_name(s: &Screen) -> String {
    format!("myPresenter {}", s.name)
}

/// A window on the screen's monitor (matched by device id), with --displays.
fn open_win(s: &Screen, r: &mut Renderer, open: bool) -> Option<Win> {
    let id = s.output.strip_prefix("display:").filter(|_| open)?;
    let windows = display::open(&[(id.to_owned(), s.width, s.height)]);
    let w = windows.windows.first()?.as_ref()?;
    let (width, height) = w.size().unwrap_or((s.width, s.height));
    // SAFETY: Win drops the swapchain before the window it presents to.
    let display = match unsafe { r.display(w.handle(), width, height) } {
        Ok(d) => Some(d),
        Err(e) => {
            eprintln!("screen {}: no swapchain, trying again every {REOPEN:?}: {e}", s.name);
            None
        }
    };
    Some(Win { held: core::hold::Held::new(w), display, opened: Instant::now(), windows })
}

/// How long an output window without a swapchain waits for its next try.
const REOPEN: std::time::Duration = std::time::Duration::from_secs(5);

impl Win {
    /// Drops a swapchain that the system refused and tries the window again. True when it has a new one.
    fn reopen(&mut self, r: &Renderer) -> bool {
        if self.display.as_ref().is_some_and(|d| d.refused) { self.display = None; }
        if self.display.is_some() || self.opened.elapsed() < REOPEN { return false; }
        self.opened = Instant::now();
        let Some((w, (width, height))) = self.windows.windows.first().and_then(Option::as_ref)
            .and_then(|w| Some((w, w.size()?))) else { return false };
        // SAFETY: Win drops the swapchain before the window it presents to.
        self.display = unsafe { r.display(w.handle(), width, height) }.ok();
        self.display.is_some()
    }
}

/// The render target, NDI sender and window of one screen; None for a screen not drawn here. The
/// NDI thread makes the sender (core::ndi_out).
fn make_target(
    s: &Screen,
    r: &mut Renderer,
    open: bool,
    ndi_out: &core::ndi_out::NdiOut,
) -> Option<Target> {
    if s.output == "none" || s.width < 4 || s.height == 0 {
        return None;
    }
    let mut screen = s.clone();
    screen.width -= screen.width % 4; // NDI conversion packs four pixels at a time
    let out = r.output(screen.width, screen.height);
    let ndi = (screen.output.starts_with("ndi:")).then(|| ndi_out.open(sender_name(&screen)));
    let win = open_win(&screen, r, open);
    let shown = match &win {
        Some(Win { windows, display, .. }) => {
            let w = windows.windows[0].as_ref().expect("window");
            let on = w.monitor().map_or_else(
                || "(monitor not connected; the window waits for it)".to_owned(),
                |m| m.device,
            );
            let mode = display.as_ref().map(|d| format!("{:?}", d.present_mode()));
            format!("-> {on} {}", mode.unwrap_or_default())
        }
        None if screen.output.starts_with("sdi:") => "-> SDI".into(),
        None if screen.output.starts_with("omt:") => format!("-> OMT \"{}\"", sender_name(&screen)),
        None if screen.output.starts_with("ndi:") => format!("-> NDI \"{}\"", sender_name(&screen)),
        None => "(offscreen)".into(),
    };
    println!(
        "screen {:<12} {}x{} {:<34} {shown}",
        screen.name,
        screen.width,
        screen.height,
        screen.output.chars().take(34).collect::<String>()
    );
    let omt = (screen.output.starts_with("omt:") && !screen.alpha)
        .then(|| core::omt_out::OmtOut::open(sender_name(&screen)));
    let sdi = core::sdi::Route::of(&screen).map(core::sdi::SdiOut::open);
    Some(Target {
        screen,
        out,
        ndi,
        video_window: core::ndi_out::VideoWindow::default(),
        omt,
        omt_pool: Vec::new(),
        last_omt: None,
        omt_stale: true,
        sdi,
        win,
        audio: None,
        drawn: None,
        dirty: true,
        opacity: 1.0,
        last_ndi: None,
        cadence: core::ndi_out::Cadence::default(),
        testing: false,
        drawn_frames: 0,
        frame: None,
    })
}

// Every output follows the same master clock. Its rate does not change the picture or route.
fn same_output(a: &Screen, b: &Screen) -> bool {
    a == &Screen { fps: a.fps, ..b.clone() }
}

/// The screens set up again while running: unchanged ones keep running untouched; a changed one
/// gets a new render target (size), NDI sender (name or kind) or window (monitor) as needed; the
/// rest are closed (an NDI sender leaves the network).
fn apply_screens(
    old: Vec<Target>,
    screens: &[Screen],
    r: &mut Renderer,
    open: bool,
    ndi_out: &core::ndi_out::NdiOut,
) -> (Vec<Target>, Vec<String>) {
    let mut old: Vec<Option<Target>> = old.into_iter().map(Some).collect();
    let (mut out, mut changed) = (Vec::new(), Vec::new());
    for s in screens {
        let kept = old
            .iter_mut()
            .find(|t| t.as_ref().is_some_and(|t| t.screen.id == s.id))
            .and_then(Option::take);
        let Some(mut t) = kept else {
            if let Some(t) = make_target(s, r, open, ndi_out) {
                changed.push(format!("{} (new)", t.screen.name));
                out.push(t);
            }
            continue;
        };
        if s.output == "none" || s.width < 4 || s.height == 0 {
            changed.push(format!("{} (closed)", t.screen.name));
            close(t, ndi_out);
            continue;
        }
        let mut screen = s.clone();
        screen.width -= screen.width % 4;
        let mut what = Vec::new();
        if (t.screen.width, t.screen.height) != (screen.width, screen.height) {
            t.out = r.output(screen.width, screen.height);
            what.push("size");
        }
        let ndi = |x: &Screen| x.output.starts_with("ndi:").then(|| sender_name(x));
        if ndi(&t.screen) != ndi(&screen) {
            // the old name leaves the network and the new one comes, both on the NDI thread's helpers
            if let Some(i) = t.ndi.take() {
                ndi_out.close(i);
            }
            t.ndi = ndi(&screen).map(|name| ndi_out.open(name));
            what.push("NDI");
        }
        let omt = |x: &Screen| (x.output.starts_with("omt:") && !x.alpha).then(|| sender_name(x));
        if omt(&t.screen) != omt(&screen) {
            t.omt = omt(&screen).map(core::omt_out::OmtOut::open);
            t.omt_pool.clear();
            what.push("OMT");
        }
        if t.screen.output != screen.output
            && (t.win.is_some() || screen.output.starts_with("display:"))
        {
            t.win = None;
            t.win = open_win(&screen, r, open);
            what.push("window");
        }
        // the rate is the master clock's; anything else (alpha, a name, a stage layout) is drawn again
        if what.is_empty() && !same_output(&t.screen, &screen) {
            what.push("settings");
        }
        if !what.is_empty() {
            changed.push(format!("{} ({})", screen.name, what.join(", ")));
            // A resized hidden output also needs one blank frame in the
            // new format, including when the OMT sender stayed the same.
            (t.last_ndi, t.dirty, t.drawn) = (None, true, None);
            t.last_omt = None;
            t.omt_stale = true;
            t.opacity = 1.0;
        }
        t.screen = screen; // an output that did not change draws nothing new
        fit_sdi(&mut t);
        out.push(t);
    }
    for t in old.into_iter().flatten() {
        changed.push(format!("{} (closed)", t.screen.name));
        close(t, ndi_out);
    }
    (out, changed)
}

/// Opens the SDI card again when its picture, card or rate is another one.
fn fit_sdi(t: &mut Target) -> bool {
    let route = core::sdi::Route::of(&t.screen);
    if t.sdi.as_ref().map(|sdi| &sdi.route) == route.as_ref() { return false; }
    t.sdi = None; // lets go of the card first
    t.sdi = route.map(core::sdi::SdiOut::open);
    true
}

/// An output that goes: its NDI sender leaves the network, its window closes (with `t`).
fn close(t: Target, ndi_out: &core::ndi_out::NdiOut) {
    if let Some(i) = t.ndi {
        ndi_out.close(i);
    }
}

/// The screens this computer draws: settings.json's when Settings set them up, else the library's
/// (imported from ProPresenter), else one NDI screen so a fresh install has an output.
fn screens_for(
    settings: &core::settings::Settings,
    library: &[Screen],
    rate: FrameRate,
) -> Vec<Screen> {
    let mut screens = if !settings.screens.is_empty() {
        settings.screens.clone()
    } else if !library.is_empty() {
        library.to_vec()
    } else {
        vec![Screen {
            id: "default-screen".into(),
            name: "Screen".into(),
            output: "ndi:myPresenter Screen".into(),
            width: 1920,
            height: 1080,
            ..Default::default()
        }]
    };
    for s in &mut screens {
        s.fps = rate.fps(); // one master rate for every output
    }
    screens
}

/// The versions a preset had before, newest first, by its id.
type Earlier = Vec<(String, Vec<(u64, engine::model::Look, Option<engine::model::StageLayout>)>)>;

/// Cards of versions before 1.84 have a copy of their preset. One that is still the same but for its
/// background or movement follows the preset again, as it is now or as it was in `earlier`.
/// Returns what to save: the store keeps few earlier versions, so a later start may not know the copy.
fn follow_presets(lib: &mut Library, auto: &core::settings::Auto, earlier: &Earlier) -> Vec<core::persist::Save> {
    use {core::persist::Save, std::sync::Arc};
    if !card::has_copies(lib) { return Vec::new(); }
    let names = |all: Vec<&String>| all.into_iter().cloned().collect::<Vec<_>>();
    let rules = show::AutoRules::learn(lib).with(auto, &names(lib.looks.iter().map(|l| &l.name).collect()),
        &names(lib.stage_layouts.iter().map(|s| &s.name).collect()));
    let mut sources = card::sources(&lib.looks, &lib.stage_layouts, &rules);
    let mut looks = lib.looks.clone();
    for n in 0..earlier.iter().map(|(_, old)| old.len()).max().unwrap_or(0) {
        let mut stages = Vec::new();
        for (id, old) in earlier {
            let (Some((_, look, stage)), Some(at)) = (old.get(n), looks.iter().position(|l| l.id == *id)) else { continue };
            let name = looks[at].name.clone();
            stages.extend(stage.clone().map(|s| engine::model::StageLayout { name: name.clone(), ..s }));
            looks[at] = engine::model::Look { name, ..look.clone() };
        }
        sources.extend(card::sources(&looks, &stages, &rules));
    }
    let (templates, rundowns) = (lib.templates.clone(), lib.rundowns.clone());
    card::follow_all(lib, &sources);
    let templates = lib.templates.iter().zip(&templates).filter(|(now, was)| now != was)
        .map(|(t, _)| Save::Template(Arc::new(t.clone())));
    templates.chain(lib.rundowns.iter().zip(&rundowns).filter(|(now, was)| now != was)
        .map(|(r, _)| Save::Rundown(r.id.clone(), Some(Arc::new(r.clone()))))).collect()
}

/// The show's part of the library as it is now: looks edited in Screens, looks and stage layouts
/// with their names now (renamed while running).
fn stage_now(cue: &Cue, lib: &Library) -> Library {
    Library {
        looks: cue
            .show
            .looks()
            .map(|(l, name)| engine::model::Look {
                name: name.to_owned(),
                ..l.clone()
            })
            .collect(),
        stage_layouts: cue.show.stage_layouts_now()
            .map(|(l, name)| engine::model::StageLayout {
                name: name.to_owned(),
                ..l.clone()
            })
            .collect(),
        ..show::stage_part(lib)
    }
}

/// What the system health checks on our side, as it is now (sent again when it changes).
fn own_now(rate: FrameRate, cue: &Cue, lib: &Library, library: core::studio::LibraryStart) -> core::studio::Own {
    let (num, den) = rate.ratio();
    let used = cue.looks_in_use();
    core::studio::Own {
        rate: (num as u32, den as u32),
        host: core::studio::host_name(),
        screens: lib.screens.clone(),
        looks: stage_now(cue, lib).looks.into_iter().filter(|l| used.contains(&l.id)).collect(),
        library,
    }
}

/// Every NDI screen's sound (with NDI sound on) and the device's: the outputs each sound goes to,
/// playing ones included. A screen keeps its mixer output while it exists.
fn route_sound(
    targets: &mut [Target],
    sound: &mut core::sound::Sound,
    ndi_mix: &mut std::collections::HashMap<String, usize>,
    device_mix: usize,
    ndi_audio: bool,
) {
    let mut routes = vec![audio::Route::to(device_mix)];
    for t in targets.iter_mut() {
        t.audio = (ndi_audio && (t.ndi.is_some() || t.omt.is_some())).then(|| {
            *ndi_mix
                .entry(t.screen.id.clone())
                .or_insert_with(|| sound.mixer.add_output(2))
        });
        routes.extend(t.audio.map(audio::Route::to));
    }
    sound.set_routes(routes);
}

fn display_choices(cue: &Cue, rules: &show::AutoRules) -> Vec<api::pb::KindChoice> {
    let choice = |kind, screen_id: &str, name: &str| api::pb::KindChoice {
        kind: core::settings::kind_to_pb(kind) as i32,
        screen_id: screen_id.to_owned(),
        name: name.to_owned(),
    };
    rules
        .look_choices()
        .map(|(k, i)| choice(k, "", cue.show.look_name_at(i)))
        .chain(rules.stage_choices().map(|(screen, k, name)| choice(k, screen, name)))
        .collect()
}

/// This computer for the first run and Settings (SetupInfo): what the frame thread knows, here;
/// [`answer_setup`] adds what asks the system.
fn setup_info(
    stored: &core::settings::Settings,
    local: bool,
    cue: &Cue,
    learned: &show::AutoRules,
    propresenter: &Option<(std::path::PathBuf, u32)>,
    screens: &[Screen],
    listening: Option<std::net::SocketAddr>,
) -> api::pb::SetupInfo {
    api::pb::SetupInfo {
        auto_learned: display_choices(cue, learned),
        stage_fallback_screen: Some(cue.show.stage_fallback_screen().map(|s| s.id.clone()).unwrap_or_default()),
        propresenter: propresenter
            .as_ref()
            .map_or_else(String::new, |p| p.0.display().to_string()),
        propresenter_presentations: propresenter.as_ref().map_or(0, |p| p.1),
        screens_in_use: screens.iter().map(core::settings::output_screen).collect(),
        listening: listening.map_or_else(String::new, |a| a.to_string()),
        ..core::settings::setup_info(stored, local)
    }
}

/// Answers with `info` from a helper thread, after adding what asks the system (audio devices,
/// monitors, the Help key in Windows Credential Manager, the backups on disk, the NDI runtime):
/// tens of milliseconds the frame thread does not wait for.
fn answer_setup(reply: api::Reply, info: api::pb::SetupInfo, backups: Option<std::path::PathBuf>) {
    std::thread::spawn(move || core::system::awaited_work(|| fill_setup(reply, info, backups)));
}

fn fill_setup(
    reply: api::Reply,
    mut info: api::pb::SetupInfo,
    backups: Option<std::path::PathBuf>,
) {
    {
        core::settings::add_machine(&mut info);
        info.help_key = core::secrets::anthropic_key().is_some();
        info.ndi_available = core::ndi_out::runtime().is_some();
        info.backups = backups
            .as_deref()
            .map(engine::store::backup::list)
            .unwrap_or_default()
            .into_iter()
            .map(|(path, bytes, unix)| api::pb::BackupFile {
                path: path.display().to_string(),
                bytes,
                time_ms: unix as i64 * 1000,
            })
            .collect();
        let _ = reply.send(Ok(api::Answer::Setup(info)));
    }
}

/// A library loaded while running (an import, a restored backup), made ready on the helper thread
/// that loaded it: the frame thread only swaps it in.
struct Swap {
    /// What the show runs on, with the library's own screens.
    stage: Library,
    /// Library prepared against the snapshot from the start of the swap.
    docs: api::Library,
    learned: show::AutoRules,
    presentations: usize,
    reply: api::Reply,
    answer: api::Answer,
}

// One whole-library replacement at a time. An import replaces content but
// preserves local plans. A restore replaces both. Live controls remain available.
struct PendingSwap {
    receiver: std::sync::mpsc::Receiver<Swap>,
    restore: bool,
    deferred_progress: std::collections::HashSet<String>,
}

impl PendingSwap {
    fn start(slot: &mut Option<Self>, restore: bool) -> std::sync::mpsc::Sender<Swap> {
        let (tx, receiver) = std::sync::mpsc::channel();
        *slot = Some(Self { receiver, restore, deferred_progress: Default::default() });
        tx
    }
}

impl Swap {
    /// The slow part, off the frame thread: copies for the API, the automatic choices learned from
    /// the slides, and the spelling net learning the library's words (on its own thread, as at start).
    fn new(
        mut new: Library,
        local: &[Screen],
        auto: &core::settings::Auto,
        previous: api::Library,
        reply: api::Reply,
        answer: api::Answer,
        api: Option<api::Api>,
        bibles: Option<String>,
    ) -> Swap {
        core::presets::gkbj::prepare(&mut new, local);
        let _ = follow_presets(&mut new, auto, &Vec::new()); // the next start saves them
        let swap = Swap {
            stage: show::stage_part(&new),
            docs: api::Library::replacement(&new, &previous),
            learned: show::AutoRules::learn(&new),
            presentations: new.presentations.len(),
            reply,
            answer,
        };
        if let (Some(api), Some(Ok(house))) = (
            api,
            spelling_base(bibles).map(|b| engine::spelling::House::load(&b)),
        ) {
            std::thread::spawn(move || {
                core::system::awaited_thread();
                api.set_spelling(engine::spelling::net::Net::new(house, &new))
            });
        }
        swap
    }
}

/// What the settings writer takes: the settings to write, and a request answered once they are.
type ToSave = (
    core::settings::Settings,
    Option<(api::Reply, api::pb::SetupInfo, Option<std::path::PathBuf>)>,
);

/// settings.json is written on a thread of its own, in order (one write took 35 ms on the server):
/// a change is live at once; the request that made it is answered once the file is written, or
/// with the reason it could not be (the change then holds until the core stops).
fn settings_writer(path: std::path::PathBuf) -> std::sync::mpsc::Sender<ToSave> {
    let (tx, rx) = std::sync::mpsc::channel::<ToSave>();
    std::thread::Builder::new()
        .name("settings".into())
        .spawn(move || {
            core::system::awaited_thread();
            for (s, answer) in rx {
                match (s.save(&path), answer) {
                    (Ok(()), Some((reply, info, backups))) => fill_setup(reply, info, backups),
                    (Err(e), Some((reply, ..))) => {
                        let _ = reply.send(Err(api::library::error(
                            api::pb::ErrorCode::Rejected,
                            format!("applied, but not written to settings.json: {e}"),
                        )));
                    }
                    (Err(e), None) => eprintln!("settings: {e}"),
                    (Ok(()), None) => {}
                }
            }
        })
        .expect("settings thread");
    tx
}

fn backdrop_pb(b: engine::model::TextBackdrop) -> api::pb::TextBackdrop {
    match b {
        engine::model::TextBackdrop::Slide => api::pb::TextBackdrop::Slide,
        engine::model::TextBackdrop::Soften => api::pb::TextBackdrop::Soften,
    }
}

/// The looks as Screens shows them, with the generated backgrounds a look can bring.
fn look_list(cue: &Cue, screens: &[Screen], backgrounds: &[background::Made]) -> api::pb::LookList {
    api::pb::LookList {
        effective_auto: Some(api::pb::AutoSettings {
            on: cue.show.auto.on,
            choices: display_choices(cue, &cue.show.auto),
        }),
        stage_start: screens
            .iter()
            .filter(|s| s.stage)
            .filter_map(|s| Some(api::pb::StageLayoutAction {
                screen_id: s.id.clone(),
                name: s.stage_layout.clone()?,
            }))
            .collect(),
        looks: cue
            .show
            .looks()
            .map(|(l, name)| api::pb::LookInfo {
                name: name.to_owned(),
                archived: l.archived,
                ..api::convert::card_look(l)
            })
            .collect(),
        backgrounds: backgrounds
            .iter()
            .map(|b| api::pb::BackgroundChoice {
                path: format!("{}{}", background::PATH, b.id),
                name: b.name.clone(),
                recipe: serde_json::to_string(&b.recipe).unwrap_or_default(),
            })
            .chain(core::cameras::list().into_iter().map(|c| api::pb::BackgroundChoice {
                path: format!("{}{}", core::cameras::CAMERA, c.id),
                name: c.name,
                ..Default::default()
            }))
            .collect(),
        stage_layouts: cue
            .show
            .stage_layouts_now()
            .map(|(l, name)| {
                let mut layout = api::convert::stage_layout(l, name);
                if core::presets::default_sermon(l) {
                    layout.speaker_monitor = Some(true);
                }
                layout
            })
            .collect(),
    }
}

/// The look each kind gets automatically now, by name, and the library's look names, for the
/// editors' thread.
fn auto_looks(cue: &Cue) -> (Vec<String>, Vec<(show::Kind, String)>) {
    use show::Kind;
    let names = cue.show.look_names().to_vec();
    let auto = [
        Kind::FullPicture,
        Kind::Lyrics,
        Kind::Scripture,
        Kind::Presentation,
    ]
    .into_iter()
    .filter_map(|k| Some((k, names.get(cue.show.auto.look(k)?)?.clone())))
    .collect();
    (names, auto)
}

/// Fonts the looks' themes and the stage layouts name now.
fn editor_fonts(cue: &Cue) -> Vec<String> {
    let text = |e: &engine::model::Element| match e {
        engine::model::Element::Text(t) => Some(t.font.clone()),
        _ => None,
    };
    let looks = cue
        .show
        .looks()
        .flat_map(|(l, _)| &l.screens)
        .filter_map(|s| s.template.as_ref())
        .flat_map(|t| t.elements.iter().filter_map(text));
    let stages = cue
        .show
        .stage_layouts_now()
        .flat_map(|(l, _)| l.elements.iter().filter_map(|e| e.element.as_ref().and_then(text)));
    looks.chain(stages).filter(|f| !f.is_empty()).collect()
}

/// The stage layout an EditStageLayout asks for, checked: a layout of the library by id, with a
/// size. Its name stays the one it has now (RenameStageLayout changes names).
fn edited_stage_layout(
    cue: &Cue,
    asked: Option<api::pb::StageLayoutInfo>,
) -> Result<engine::model::StageLayout, String> {
    let asked = asked.ok_or("EditStageLayout needs a layout")?;
    let (_, name) = cue
        .show
        .stage_layouts_now()
        .find(|(l, _)| !asked.id.is_empty() && l.id == asked.id)
        .ok_or_else(|| format!("no stage layout with id \"{}\"", asked.id))?;
    api::convert::validate_stage(&asked).map_err(|e| e.message)?;
    let mut layout = api::convert::stage_layout_back(&asked);
    if !(layout.size[0] > 0.0 && layout.size[1] > 0.0) {
        return Err("a stage layout needs a size".into());
    }
    layout.name = name.to_owned();
    Ok(layout)
}

/// Check both halves and the editor's original snapshot before touching either output.
fn edited_preset(
    cue: &Cue, screens: &[Screen], edit: api::pb::EditDisplayPreset,
) -> Result<(engine::model::Look, Option<engine::model::StageLayout>), api::pb::Error> {
    use api::{library::error, pb::ErrorCode};
    let preset = edit.preset.ok_or_else(|| error(ErrorCode::BadRequest, "Choose a preset."))?;
    // A checked edit describes the complete layout. Undo and older versions
    // can remove a design (or a row) that did not exist in the saved version.
    // Keep the patch semantics of older clients that omit the snapshot.
    let complete = edit.expected.is_some();
    if let Some(expected) = edit.expected {
        let current = look_list(cue, screens, &[]);
        let look = preset.look.as_ref().and_then(|l| current.looks.iter().find(|x| x.id == l.id));
        let stage = preset.stage.as_ref().and_then(|l| current.stage_layouts.iter().find(|x| x.id == l.id));
        if look != expected.look.as_ref() || stage != expected.stage.as_ref() {
            return Err(error(ErrorCode::StaleRevision, "The preset has changed. Reopen it before saving."));
        }
    }
    let look = edited_look(cue, screens, preset.look, complete).map_err(|e| error(ErrorCode::BadRequest, e))?;
    let stage = preset.stage.map(|s| edited_stage_layout(cue, Some(s))).transpose()
        .map_err(|e| error(ErrorCode::BadRequest, e))?;
    if stage.as_ref().is_some_and(|layout| layout.name != look.name) {
        return Err(error(ErrorCode::BadRequest, "Choose the stage layout of the same preset."));
    }
    Ok((look, stage))
}

/// The look an EditLook asks for, checked: a look of the library, screens this computer has, a
/// generated background or none. Its name stays the one it has now (RenameLook changes names).
fn edited_look(
    cue: &Cue,
    screens: &[Screen],
    asked: Option<api::pb::LookInfo>,
    complete: bool,
) -> Result<engine::model::Look, String> {
    use engine::model::{ScreenLook, TextBackdrop};
    let asked = asked.ok_or("EditLook needs a look")?;
    api::convert::validate_slide_motions(&asked).map_err(|e| e.message)?;
    if !asked.slide_motions.is_empty() || asked.directions.iter().any(|v| !v.slide_id.is_empty()) {
        return Err("Slide animations belong to a song card.".into());
    }
    let (now, name) = cue
        .show
        .looks()
        .find(|(l, _)| !asked.id.is_empty() && l.id == asked.id)
        .ok_or_else(|| format!("no look with id \"{}\"", asked.id))?;
    let background = match asked.background.trim() {
        "" => None,
        b if api::convert::made(&api::convert::renew(b)) => Some(api::convert::renew(b)),
        b => return Err(format!("background \"{b}\": one made of layers, or none")),
    };
    let mut look = engine::model::Look {
        name: name.to_owned(),
        text_backdrop: match api::pb::TextBackdrop::try_from(asked.text_backdrop) {
            Ok(api::pb::TextBackdrop::Soften) => TextBackdrop::Soften,
            _ => TextBackdrop::Slide,
        },
        background,
        ..now.clone()
    };
    api::convert::read_animation(&asked, &mut look);
    if complete {
        look.screens.retain(|current| asked.screens.iter().any(|s| s.screen_id == current.screen_id));
    }
    for s in &asked.screens {
        if !screens.iter().any(|x| x.id == s.screen_id) {
            // The preset can still have a row for an output that is gone, such as the screen of a
            // fresh install after Settings set up another one. That row stays as it was saved.
            if now.screens.iter().any(|x| x.screen_id == s.screen_id) { continue; }
            return Err(format!("no screen with id \"{}\"", s.screen_id));
        }
        let i = match look.screens.iter().position(|x| x.screen_id == s.screen_id) {
            Some(i) => i,
            None => {
                look.screens.push(ScreenLook {
                    screen_id: s.screen_id.clone(),
                    ..Default::default()
                });
                look.screens.len() - 1
            }
        };
        let x = &mut look.screens[i];
        (x.foreground, x.background, x.props) = (s.foreground, s.background, s.props);
        (x.messages, x.announcements, x.live_video) = (s.messages, s.announcements, s.live_video);
        // a theme sent is the screen's now; none and not themed: the slides as designed (an older
        // client sends themed rows without their theme, which keeps it)
        match &s.template {
            Some(t) => x.template = Some(api::convert::slide_back(t)),
            None if !s.themed => x.template = None,
            None => {}
        }
        if let Some(d) = &s.design {
            api::convert::validate_screen_design(d).map_err(|e| e.message)?;
            x.design = api::convert::screen_design_back(d);
        } else if complete {
            x.design = None;
        }
        if let Some(b) = &s.band {
            x.band = api::convert::band_back(b);
        }
    }
    Ok(look)
}

/// A ProPresenter folder as a library, through the spelling net like any other input.
fn import_propresenter(
    pp: &std::path::Path,
    bibles_flag: Option<String>,
) -> Result<(Library, engine::import::propresenter::Report), &'static str> {
    let (mut imported, report) = engine::import::propresenter::import(pp);
    if imported.presentations.is_empty() {
        return Err("No readable ProPresenter presentations were found. The library is unchanged.");
    }
    println!(
        "imported {} presentations from {} ({} files skipped)",
        imported.presentations.len(),
        pp.display(),
        report.skipped.len()
    );
    match spelling_base(bibles_flag.clone()).map(|b| engine::spelling::House::load(&b)) {
        Some(Ok(house)) => {
            let bibles: Vec<engine::bible::Bible> = core::prep::bible_files(&bible_dirs(bibles_flag))
                .iter()
                .filter(|(b, _)| matches!(b.language.as_str(), "id" | "en"))
                .filter_map(|(_, file)| serde_json::from_slice(&std::fs::read(file).ok()?).ok())
                .collect();
            let refs: Vec<&engine::bible::Bible> = bibles.iter().collect();
            let net = engine::spelling::net::Net::new(house, &imported);
            let (mut made, mut docs) = (0, 0);
            for p in &mut imported.presentations {
                if matches!(p.library.as_str(), "Song" | "SING") { continue; }
                let n = engine::spelling::net::correct_presentation(&net, p, &refs).len();
                made += n;
                docs += usize::from(n > 0);
            }
            println!("spelling: {made} corrections in {docs} presentations, recorded for undo");
        }
        Some(Err(e)) => eprintln!("spelling rules not loaded, imported as typed: {e}"),
        None => eprintln!("no spelling data found (data/spelling), imported as typed"),
    }
    Ok((imported, report))
}

#[derive(Default)]
struct TimingHistory(std::collections::VecDeque<f64>);

// Publish only after the worker commits the file or collection. No local paths in the event.
fn media_shelf_changed(api: Option<api::Api>) {
    if let Some(api) = api {
        api.event(api::pb::event::Kind::MediaShelfChanged(api::pb::Empty {}));
    }
}

/// The server chooses the set of saved cards. Locked cards use their template
/// as the source, so a rundown query only visits the rundown's own items.
fn saved_attachment_items(docs: &api::Library, document: &str) -> Option<Vec<String>> {
    if let Some(r) = docs.rundown(document) {
        Some(r.doc.segments.iter().flat_map(|s| s.before.iter().chain(&s.after)).map(|item| item.id.clone()).collect())
    } else {
        docs.template(document).map(|t| t.doc.segments.iter()
            .flat_map(|s| &s.items).map(|item| item.id.clone()).collect())
    }
}

fn saved_attachment_card(docs: &api::Library, card: &api::pb::PlanAttachmentCard) -> bool {
    !card.item_id.is_empty() && saved_attachment_items(docs, &card.document_id).is_some_and(|ids| ids.contains(&card.item_id))
}

impl TimingHistory {
    const CAPACITY: usize = 36_000;

    fn push(&mut self, ms: f64) {
        if self.0.len() == Self::CAPACITY {
            self.0.pop_front();
        }
        self.0.push_back(ms);
    }

    fn len(&self) -> usize {
        self.0.len()
    }

    fn clear(&mut self) {
        self.0.clear();
    }

    fn recent_max(&self, frames: usize) -> f64 {
        self.0.iter().rev().take(frames).copied().fold(0.0, f64::max)
    }

    // Used at the end of a reporting window, immediately before clearing it, or at exit.
    fn percentile(&mut self, quantile: f64) -> f64 {
        let ms = self.0.make_contiguous();
        ms.sort_by(f64::total_cmp);
        ms.get((ms.len().saturating_sub(1) as f64 * quantile) as usize).copied().unwrap_or(0.0)
    }
}

fn main() {
    #[cfg(target_os = "macos")]
    if std::env::args_os().any(|arg| arg == "--desktop" || arg == "--sync") {
        // The menu agent can arrive before the operator. Protect access
        // tokens, recovery material and snapshots from their first write.
        // SAFETY: this is the process entry point, before any worker starts.
        unsafe { libc::umask(0o077) };
    }
    #[cfg(target_os = "macos")]
    if std::env::args_os().nth(1).as_deref() == Some(std::ffi::OsStr::new(display::hold::ASIDE)) {
        return display::hold::aside();
    }
    #[cfg(target_os = "macos")]
    if std::env::args_os().nth(1).as_deref() == Some(std::ffi::OsStr::new("--sync")) {
        if let Err(e) = core::backup::macos::run() {
            fail(&format!("myPresenter Sync: {e}"));
        }
        return;
    }
    #[cfg(target_os = "macos")]
    if std::env::args().any(|arg| arg == "--displays") {
        return display::run(run);
    }
    run();
}

fn run() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1))
            .cloned()
    };
    let flag = |name: &str| args.iter().any(|a| a == name);
    let quit = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    #[cfg(unix)]
    let desktop = flag("--desktop").then(|| {
        let data = core::settings::data_dir();
        let owner = core::desktop::Desktop::start(&data, quit.clone())
            .unwrap_or_else(|e| fail(&format!("desktop: {e}")));
        if let Err(e) = core::desktop::log(&data) {
            eprintln!("log: {e}");
        }
        #[cfg(target_os = "macos")]
        if let Err(e) = core::preview::recover_regions(&data) {
            eprintln!("preview cleanup: {e}");
        }
        #[cfg(target_os = "macos")]
        if let Some(id) = opt("--operator-screen").and_then(|n| n.parse().ok()) {
            display::set_operator_screen(id);
        }
        core::backup::install(&data).unwrap_or_else(|e| fail(&format!("transfer: {e}")));
        #[cfg(target_os = "macos")]
        if std::env::var("MP_BOOTH_SYNC").as_deref() == Ok("1")
            && let Err(e) = core::backup::macos::start()
        {
            eprintln!("myPresenter Sync: {e}");
        }
        owner
    });
    let library = opt("--library");
    let wanted = opt("--presentation").unwrap_or_default().to_lowercase();
    let seconds: f64 = opt("--seconds")
        .and_then(|s| s.parse().ok())
        .unwrap_or(20.0);
    let advance: f64 = opt("--advance").and_then(|s| s.parse().ok()).unwrap_or(4.0);
    let snapshots = opt("--snapshots").map(std::path::PathBuf::from);
    let settings_path = opt("--settings")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| core::settings::data_dir().join("settings.json"));
    // The operator window asks for an update itself when the engine keeps stopping (core::update::fetch).
    if flag("--fetch-update") || flag("--apply-update") {
        // Damaged settings must not keep the repair away, and a missing file is the engine's to make.
        let cfg = settings_path.exists()
            .then(|| core::settings::Settings::load_or_create(&settings_path).ok()).flatten()
            .unwrap_or_default().update;
        let failed = match opt("--apply-update") {
            Some(version) => core::update::apply_fetched(&cfg, &version),
            None => match core::update::fetch(&cfg, |line| println!("{line}")) {
                Ok(()) => return,
                Err(e) => e,
            },
        };
        fail(&failed);
    }
    // `stored` is the file (what Settings shows and saves); `settings` is this run's, with flags
    // applied. Every change Settings saves applies while running.
    let mut stored =
        core::settings::Settings::load_or_create(&settings_path).unwrap_or_else(|e| fail(&e));
    core::presets::gkbj::outputs(&mut stored.screens);
    stored.start_at_sign_in = core::system::starts_at_sign_in();
    core::cameras::set(&stored.cameras);
    let mut settings = stored.clone();
    // The master clock: --rate for one run, else Settings' frame rate (Screens, or the system health
    // setting it to vMix's master; Settings::rate).
    let mut rate: FrameRate = opt("--rate")
        .map_or(Ok(settings.rate()), |r| r.parse())
        .unwrap_or_else(|e| fail(&e));
    if let Some(a) = opt("--api") {
        settings.api.listen = a;
    }
    if let Some(d) = opt("--audio-device") {
        settings.audio.output = d;
    }
    if let Some(c) = opt("--audio-channels") {
        settings.audio.channels = c.split(',').filter_map(|c| c.trim().parse().ok()).collect();
    }
    if let Some(d) = opt("--audio-delay-ms").and_then(|d| d.parse().ok()) {
        settings.audio.delay_ms = d;
    }
    if flag("--ndi-audio") {
        settings.audio.ndi = true;
    }
    // After a crash the supervisor's windows show the last picture, and ours open under them.
    #[cfg(windows)]
    if let Some(holder) = opt("--hold") { core::hold::start(&holder, flag("--covered")); }
    #[cfg(target_os = "macos")]
    if flag("--desktop") && flag("--displays") { core::hold::start(&core::settings::data_dir()); }
    // The supervisor asks this process to quit by closing its standard input.
    if flag("--supervised") || flag("--desktop") { core::system::prioritize_playback(); }
    if flag("--supervised") {
        let quit = quit.clone();
        std::thread::spawn(move || {
            let _ = std::io::copy(&mut std::io::stdin(), &mut std::io::sink());
            quit.store(true, std::sync::atomic::Ordering::Relaxed);
        });
    }
    let updates = core::update::Updates::start(settings.update.clone());
    // the version in core.log first, so a report from any computer says which one ran
    match updates.to_pb().version.as_str() {
        "" => println!("myPresenter, a development build"),
        v => println!("myPresenter {v}"),
    }
    // Windows Firewall: whether our NDI rule exists (netsh takes about 100 ms: never on the frame thread).
    // Shared with Readiness, which offers the rule; found until netsh answers, so it never flashes.
    let ndi_firewall = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(cfg!(windows)));
    let check_firewall = {
        let ndi_firewall = ndi_firewall.clone();
        move |allow: bool| {
            let ndi_firewall = ndi_firewall.clone();
            std::thread::spawn(move || {
                core::system::awaited_thread();
                if allow {
                    match core::system::allow_ndi() {
                        Ok(()) => println!("firewall: NDI allowed on private and domain networks"),
                        Err(e) => eprintln!("firewall rule for NDI not added: {e}"),
                    }
                }
                let on = core::system::ndi_firewall();
                ndi_firewall.store(on, std::sync::atomic::Ordering::Relaxed);
            });
        }
    };
    if cfg!(windows) {
        check_firewall(false);
    }

    let sync = (cfg!(unix) && flag("--desktop"))
        || (flag("--supervised") && std::env::var_os("MP_BOOTH_SYNC").is_some());
    let sync_dir = (sync && opt("--store").is_none() && opt("--settings").is_none())
        .then(|| core::settings::data_dir().join("sync"));
    let reviewing = settings.first_run && sync_dir.as_ref().is_some_and(|d| d.join("review").is_file());
    let mut store_link = None; // (saves, store thread) when the library comes from the store
    let mut store_at = None; // (store, backups, keep), for the backup before an update
    let mut library_start = core::studio::LibraryStart::default();
    let mut earlier = Vec::new(); // the versions before this one of each preset, for cards that copied one
    let lib: Library = match &library {
        Some(json) => serde_json::from_slice(
            &std::fs::read(json).unwrap_or_else(|e| fail(&format!("{json}: {e}"))),
        )
        .unwrap_or_else(|e| fail(&e.to_string())),
        None => {
            let path = opt("--store")
                .map(std::path::PathBuf::from)
                .unwrap_or_else(|| core::settings::data_dir().join("library.db"));
            if let Some(dir) = path.parent() {
                std::fs::create_dir_all(dir)
                    .unwrap_or_else(|e| fail(&format!("{}: {e}", dir.display())));
            }
            let existing = path.is_file();
            let backups = opt("--backup-dir")
                .map(std::path::PathBuf::from)
                .unwrap_or_else(|| settings.backup_dir(&path));
            let keep = settings.backup.keep;
            use engine::store::Store;
            let (mut s, mut lib, recovered) = engine::store::backup::open_or_recover(&path, &backups, unix_now())
                .unwrap_or_else(|e| fail(&format!("{}: {e}", path.display())));
            if let Some(taken) = recovered {
                eprintln!("{} was damaged: the backup of {} replaces it", path.display(), engine::store::backup::stamp(taken));
            }
            library_start.restored = recovered;
            let import = opt("--import");
            if let Some(pp) = &import {
                let (imported, _) =
                    import_propresenter(std::path::Path::new(pp), opt("--bibles")).unwrap_or_else(|e| fail(e));
                if existing {
                    engine::store::backup::rotate(&s, &backups, keep, unix_now())
                        .unwrap_or_else(|e| fail(&format!("backup before import: {e}")));
                }
                s.import_content(&imported)
                    .unwrap_or_else(|e| fail(&format!("store import: {e}")));
                lib = s.load().unwrap_or_else(|e| fail(&format!("store load: {e}")));
            }
            if (!existing || import.is_none()) && engine::store::backup::due(&backups, unix_now()) {
                match engine::store::backup::rotate(&s, &backups, keep, unix_now()) {
                    Ok(b) => println!("store {} backed up to {}", path.display(), b.display()),
                    Err(e) => {
                        eprintln!("backup to {} failed: {e}", backups.display()); // the show goes on
                        library_start.backup_failed = true;
                    }
                }
            }
            let current = screens_for(&settings, &lib.screens, rate);
            if core::presets::complete(&mut lib, &current) {
                s.save_catalog(&lib).unwrap_or_else(|e| fail(&format!("display presets: {e}")));
            }
            if card::has_copies(&mut lib) {
                for look in lib.looks.iter().filter(|l| !l.id.is_empty()) {
                    match s.preset_history(&look.id) {
                        Ok(old) => earlier.push((look.id.clone(), old)),
                        Err(e) => eprintln!("preset history: {e}"), // those cards keep their layout
                    }
                }
            }
            // The store moves to its own thread (saves, nightly backups): the frame thread never
            // waits on a disk.
            store_at = Some((path.clone(), backups.clone(), keep));
            store_link = Some(core::persist::spawn_booth(sync_dir.clone(), s, backups, keep));
            lib
        }
    };
    // Screens belong to this computer (screens_for). Transitions and Undo keep the stage metadata
    // they need. Presentations live in the API library.
    let mut lib = lib;
    core::presets::gkbj::prepare(&mut lib, &settings.screens);
    for save in follow_presets(&mut lib, &settings.auto, &earlier) {
        if let Some((saves, _)) = &store_link { let _ = saves.send(save); }
    }
    let mut library_screens = lib.screens.clone(); // the library's own (ProPresenter's)
    lib.screens = screens_for(&settings, &library_screens, rate);
    if settings.screens.is_empty() && library_screens.is_empty() {
        println!("no screens set up: sending one NDI screen, \"myPresenter Screen\"");
    }
    // --soak cycles through every matching presentation (the whole library with no filter)
    let soak = flag("--soak");
    // Without --presentation or --soak nothing is on air at start (a service, or a fresh install
    // with an empty library) and the autopilot is off: the show is the API clients'.
    let benchmark = soak || opt("--presentation").is_some();
    let matching: Vec<String> = if benchmark {
        let mut matches: Vec<_> = lib.presentations.iter()
            .filter(|p| p.name.to_lowercase().contains(&wanted) && !p.slides_in_order().is_empty())
            .collect();
        matches.sort_by_key(|p| p.name.to_lowercase() != wanted);
        matches.iter().map(|p| p.id.clone()).collect()
    } else {
        Vec::new()
    };
    let start = benchmark.then(|| matching.first().unwrap_or_else(|| fail("no presentation matches")));
    let advance = if benchmark { advance } else { 0.0 };
    let mut docs = api::Library::from_model(&lib);
    let rules = show::AutoRules::learn(&lib);
    let stage = show::stage_part(&lib);
    drop(lib);
    let mut lib = std::sync::Arc::new(stage);
    let report_every: f64 = opt("--report-every")
        .and_then(|s| s.parse().ok())
        .unwrap_or(300.0);
    // A screen that does not change is not drawn, converted or read back again; its last NDI frame
    // goes out again about once a second, from the buffer already converted, or every frame when it
    // carries sound or with the per-computer setting ndi.still_every_frame.
    let still_every_frame = settings.ndi.still_every_frame;
    if still_every_frame {
        println!("NDI: a screen that does not change sends its frame every time (ndi.still_every_frame)");
    }
    // For A/B checks: every screen drawn, read back and compressed on the frame thread every frame,
    // and alpha screens always UYVA, as before docs/perf/gpu-contention.md.
    let every_frame = std::env::var_os("MYPRESENTER_EVERY_FRAME").is_some();
    // The public demo has no displays: its screens are only drawn when a browser cannot draw them.
    let monitors_only = flag("--monitors-only");
    // Off unless asked: on the church PC neither class measurably helped (docs/perf/gpu-contention.md)
    if let Ok(class) = std::env::var("MYPRESENTER_GPU_PRIORITY") {
        println!("{}", core::gpu::set_priority(&class));
    }
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = Renderer::new(font, flag("--system-fonts"));
    r.monitor_cache_budget();
    core::slides::SYSTEM_FONTS.store(flag("--system-fonts"), std::sync::atomic::Ordering::Relaxed);
    let editors = core::editors::spawn(flag("--system-fonts"));
    let font_samples = core::editors::spawn_font_samples(flag("--system-fonts"));
    let media_posters = core::editors::spawn_media_posters();
    let media_shelf = core::import::MediaWorker::spawn("media shelf");
    let media_copies = core::import::MediaWorker::spawn("media copies");
    let decks = core::import::MediaWorker::spawn("presentation imports");
    let mut canva_sync = core::import::CanvaSync::default();
    let mut media_sync = core::import::MediaSync::default();
    // the YouTube songs of upcoming rundowns, downloaded before the service (checked every minute)
    let mut music_asked: Option<Instant> = None;
    // something sounded that no device and no screen carried; until the operator chooses an output
    let mut sound_lost = false;
    let (draft_output, draft_ready, draft_worker) = core::draft_output::spawn(flag("--system-fonts"));
    let draft_output = std::sync::Arc::new(draft_output);
    r.ndi_opaque_uyvy &= !every_frame;
    println!(
        "adapter: {}, hardware video: {}",
        r.adapter(),
        r.hardware_video()
    );
    match start.and_then(|id| docs.presentation(id)).map(|p| p.doc.as_ref()) {
        Some(p) => println!(
            "rate: {rate} fps; presentation: {} / {} ({} slides)",
            p.library,
            p.name,
            p.slides_in_order().len()
        ),
        None => println!(
            "rate: {rate} fps; nothing on air until a client sends a command ({} presentations)",
            docs.presentations().count()
        ),
    }
    // NDI workers manage their own senders (core::ndi_out);
    // the runtime loads when a screen sends NDI (--ndi loads it at start, for tests)
    let ndi_out = core::ndi_out::NdiOut::start();
    if flag("--ndi") {
        core::ndi_out::runtime();
    }
    let open_windows = flag("--displays");
    for m in display::monitors() {
        println!(
            "monitor {} {:?}{} {} {}",
            m.device,
            m.rect,
            if m.primary { " primary" } else { "" },
            m.name,
            m.id
        );
    }
    let mut targets: Vec<Target> = lib
        .screens
        .iter()
        .filter(|_| !reviewing)
        .filter_map(|s| make_target(s, &mut r, open_windows, &ndi_out))
        .collect();

    // Presentations and playlists as edited through the API; the cue engine and the API share it.
    // imported decks' pictures live next to the library they belong to (--imports: elsewhere, for tests)
    let imports = opt("--imports")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| {
            opt("--store")
                .and_then(|s| {
                    std::path::Path::new(&s)
                        .parent()
                        .map(std::path::Path::to_path_buf)
                })
                .unwrap_or_else(core::settings::data_dir)
                .join("imports")
        });
    core::song_scenes::load(&imports);
    let mut cue =
        Cue::new_with_auto(lib.clone(), docs.clone(), start.map(String::as_str), rules).expect("chosen from the library");
    // learned from the library's slides; this computer's choices go over them (again when Settings changes them)
    // a cell: Settings answers read it, a stage layout rename changes it
    let learned = std::cell::RefCell::new((*cue.show.auto).clone());
    cue.show.auto = std::sync::Arc::new(learned.borrow().clone().with(
        &settings.auto,
        cue.show.look_names(),
        cue.show.stage_names(),
    ));
    cue.show.standby_picture = Some(settings.standby_picture.clone()).filter(|p| !p.is_empty());
    if let Some(since) = opt("--take-again").and_then(|ms| ms.parse().ok()) {
        match cue.take_again(since, 0.0) {
            Ok(()) => println!("the last slide is on air again after the stop"),
            Err(why) => println!("no slide put back on air after the stop: {why}"),
        }
    }
    // Standby survives a restart of the core, as the screens showed it. The next slide ends it.
    let standby_path = settings_path.with_extension("standby");
    if standby_path.exists() {
        cue.show.restore_standby();
    }
    let mut standby_mark = cue.show.standby_on();
    if !settings.stage.fallback_screen.is_empty() {
        cue.show.stage_fallback = Some(settings.stage.fallback_screen.clone());
    }
    if let Some(name) = opt("--stage-layout") {
        cue.show.set_stage_layout(&name);
    }
    if advance > 0.0 && let Some(t) = lib.timers.first() {
        cue.show.start_timer(&t.name, 0.0);
    }
    // The API: commands queue here and are applied at the next frame, by this thread only.
    let (queue, commands) = std::sync::mpsc::channel();
    let own_queue = queue.clone(); // the prep job's prepared documents, and those held back while on air
    // A MIDI key or an OSC message goes through the same queue as a press in the app.
    let press: core::controllers::Send = {
        let queue = std::sync::Mutex::new(queue.clone());
        std::sync::Arc::new(move |cmd| {
            let live = api::Command::Live(api::pb::LiveCommand { expected: None, cmd: Some(cmd) });
            let _ = queue.lock().unwrap_or_else(|e| e.into_inner()).send((live, api::reply_channel().0));
        })
    };
    core::controllers::set(&settings.controllers, &press);
    let media_collections = core::import::MediaCollections::new(&imports);
    let api_addr: std::net::SocketAddr = settings
        .api
        .listen
        .parse()
        .unwrap_or_else(|e| fail(&format!("API address: {e}")));
    let booth_access = core::remote::Access::load(settings_path.with_extension("access.json"))
        .map_err(|e| eprintln!("booth access profile unavailable: {e}"))
        .ok();
    let attachment_importing = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
    let mut api = match api::start(
        api::Config {
            addr: api_addr,
            token: Some(settings.api.token.clone()),
            booth_access: booth_access.clone().map(|access| access as std::sync::Arc<dyn api::BoothAccess>),
            ..Default::default()
        },
        &docs,
        std::sync::Arc::new(queue),
    ) {
        Ok((api, server)) => {
            println!("api: ws://{}/api", server.addr);
            #[cfg(unix)]
            if let Some(owner) = &desktop {
                owner.publish(server.addr, api.session());
                // On Mac only the separately locked --sync agent owns the
                // queue, the status item and its process-wide quit signal.
                #[cfg(not(target_os = "macos"))]
                std::thread::spawn(|| {
                    if let Err(e) = core::backup::run(core::settings::data_dir()) {
                        eprintln!("transfer: {e}");
                    }
                });
            }
            if let Some(access) = &booth_access {
                access.set_frame_rate(rate);
                access.set_endpoint(server.addr);
                access.start(docs.clone(), imports.clone(), std::sync::Arc::downgrade(&draft_output));
            }
            Some((api, server))
        }
        Err(e) => {
            #[cfg(unix)]
            if desktop.is_some() {
                fail(&format!("api on {api_addr} not started: {e}"));
            }
            eprintln!("api on {api_addr} not started: {e}"); // the show runs without it
            None
        }
    };
    // Bibles are listed on a helper thread, and each is read when asked for, from data/bibles beside
    // the program or the working folder, the per-computer folder, and --bibles; then the spelling
    // net, which learns the library's words and lines (edits before then pass as typed).
    if let Some((api, _)) = &api {
        let api = api.clone();
        let dirs = bible_dirs(opt("--bibles"));
        api.set_bible_folder(core::settings::data_dir().join("bibles"));
        api.set_bible_source(core::free_bibles::get);
        let lib_words = lib.clone();
        let spelling_at = spelling_base(opt("--bibles"));
        std::thread::spawn(move || {
            core::system::awaited_thread();
            let bibles = core::prep::bible_files(&dirs);
            println!(
                "bibles: {}",
                bibles
                    .iter()
                    .map(|(b, _)| b.abbreviation.as_str())
                    .collect::<Vec<_>>()
                    .join(" ")
            );
            api.set_bible_files(bibles);
            match spelling_at.map(|b| engine::spelling::House::load(&b)) {
                Some(Ok(house)) => {
                    api.set_spelling(engine::spelling::net::Net::new(house, &lib_words));
                    println!("spelling: house rules loaded");
                }
                Some(Err(e)) => eprintln!("spelling rules not loaded, text passes as typed: {e}"),
                None => eprintln!("no spelling data found (data/spelling), text passes as typed"),
            }
        });
    }
    let lyric_review = api.as_ref().map(|(api, _)| core::prep::spawn_lyric_review(api.clone()));
    // The background spelling pass is for other preparation text. Songs use the explicit review.
    let prep = api.as_ref().and_then(|(api, _)| {
        core::prep::start(api.clone(), own_queue.clone(), "free+claude".into())
    });
    if let Some(p) = &prep {
        for job in core::prep::playlist_jobs(&docs) {
            let _ = p.send(job);
        }
    }
    // System health (core::studio): its own thread reads vMix, OBS and the network
    // link; it sees our screens' receivers through `health_outputs`, refreshed below.
    let health_outputs = core::studio::Outputs::default();
    let mut health_looks = cue.looks_in_use();
    let probe = core::diagnostics::Probe::default();
    let mut frame_window = core::diagnostics::FrameWindow::default();
    let mut flight = if flag("--supervised") || flag("--desktop") {
        core::flight::Recorder::start(core::settings::data_dir().join("logs"))
    } else {
        None
    };
    let health = core::studio::spawn(
        core::studio::Config::new(&settings),
        own_now(rate, &cue, &lib, library_start),
        health_outputs.clone(),
        probe.clone(),
        ndi_firewall.clone(),
        api.as_ref().map(|(api, _)| api.clone()),
        own_queue.clone(),
    );
    let mut held_back: Vec<(api::Command, api::Reply)> = Vec::new();
    // Operator previews in shared memory, while a client on this computer asks for them.
    let mut previews = core::preview::Previews::default();
    let mut scenes = core::web_scene::Exporter::default();
    let mut look_ahead = false;
    let mut laptop_share = core::laptop::input().share();
    if flag("--previews") || flag("--ui-previews") {
        let ask = |screen: &Screen, next: Vec<api::pb::LiveCommand>, (width, height, max_fps)| {
            api::pb::PreviewRequest {
                screen_id: screen.id.clone(),
                next,
                width,
                height,
                max_fps,
                scene: 0,
            }
        };
        let next = || {
            let next = api::pb::live_command::Cmd::Next(api::pb::Empty {});
            vec![api::pb::LiveCommand { expected: None, cmd: Some(next) }]
        };
        let mut asked: Vec<_> = Vec::new();
        if flag("--ui-previews") {
            // as ui/lib/show/previews.dart asks: the program ("Screen", else the first audience
            // screen) and its Next, and every stage screen
            let program = targets
                .iter()
                .find(|t| t.screen.name == "Screen")
                .or_else(|| targets.iter().find(|t| !t.screen.stage));
            if let Some(t) = program {
                asked.push(ask(&t.screen, vec![], (640, 360, 30.0)));
                asked.push(ask(&t.screen, next(), (480, 270, 15.0)));
            }
            for t in targets.iter().filter(|t| t.screen.stage) {
                asked.push(ask(&t.screen, vec![], (480, 270, 15.0)));
            }
        } else {
            asked = targets
                .iter()
                .map(|t| ask(&t.screen, vec![], (640, 360, 0.0)))
                .collect();
            if let Some(t) = targets.iter().find(|t| !t.screen.stage) {
                asked.push(ask(&t.screen, next(), (640, 360, 0.0)));
            }
        }
        let screens: Vec<&Screen> = targets.iter().map(|t| &t.screen).collect();
        match previews.set(0, &asked, &screens, &r) {
            Ok(info) => println!("previews: {}", info.previews.len()),
            Err(e) => eprintln!("previews: {e}"),
        }
        look_ahead = true;
    }
    let mut cache = Cache::default();
    cache.stage_indonesian = settings.operator.language == "id";
    cue.refresh_stage_next(0.0);
    let warm = Instant::now();
    cache.warm(&cue.show, targets.iter().map(|t| &t.screen), &mut r);
    println!(
        "glyphs warmed for the presentation in {:.0} ms",
        warm.elapsed().as_secs_f64() * 1e3
    );
    let mut need_preload = !cache.preload(
        &cue.show,
        targets.iter().map(|t| (&t.screen, &t.out)),
        0.0,
        rate.fps(),
        &mut r,
        std::time::Duration::MAX,
    );

    let (num, den) = rate.ratio();
    // One frame before the clock starts, so first-use costs (pipelines, decoder start) miss no deadline.
    r.update(0.0);
    render_all(
        &cue.show,
        &mut targets,
        0.0,
        rate.fps(),
        &mut cache,
        &mut r,
        every_frame,
        false,
        !monitors_only,
    );
    r.wait();
    // Sound: one stereo mix per NDI screen (settings.audio.ndi), sent with its video, and one for
    // the device. The device's mix exists even without a device, so Settings can turn one on while
    // the show runs; devices open on a helper thread (opening takes up to a few hundred ms).
    let mut mixer = audio::Engine::new((num, den));
    let device_mix = mixer.add_output(2);
    let mut sound = core::sound::Sound::new(mixer, Vec::new(), rate.fps());
    let mut ndi_mix = std::collections::HashMap::new(); // screen id -> its mixer output
    route_sound(
        &mut targets,
        &mut sound,
        &mut ndi_mix,
        device_mix,
        settings.audio.ndi,
    );
    // The preview worker starts alongside the output setup. Finish opening
    // its separate graphics device before the first Live deadline, but
    // don't let an unresponsive preview driver prevent Live from starting.
    if let Err(err) = draft_ready.recv_timeout(std::time::Duration::from_secs(2)) {
        eprintln!("starting Live without a ready layout preview: {err}");
    }
    let mut clock = FrameClock::new(num, den);
    let clock_start = clock.start(); // the device times its samples from it
    let (opened_tx, opened_rx) =
        std::sync::mpsc::channel::<(u64, Option<audio::device::DeviceOut>)>();
    let open_device = move |generation: u64, cfg: Option<audio::device::Config>| {
        let tx = opened_tx.clone();
        std::thread::spawn(move || {
            core::system::live_thread();
            let out = cfg.and_then(
                |c| match audio::device::DeviceOut::open(&c, 2, clock_start) {
                    Ok(d) => Some(d),
                    Err(e) => {
                        eprintln!("audio device {}: {e}; the show runs without it", c.device);
                        None
                    }
                },
            );
            let _ = tx.send((generation, out));
        });
    };
    let (mut device_generation, mut device_out) = (0u64, None::<audio::device::DeviceOut>);
    let mut device_gain = 10f32.powf(settings.audio.gain_db / 20.0);
    let mut opened_generation = None;
    open_device(device_generation, settings.device_config());
    // What the first run and Settings read about this computer (SetupInfo)
    let propresenter = core::settings::find_propresenter();
    // changes that apply between frames, after this frame went out: new outputs, a new frame rate,
    // a new library from an import or a backup; and the requests that wait for them
    let mut pending_screens: Option<Vec<Screen>> = None;
    let mut pending_rate: Option<FrameRate> = None;
    let mut pending_swap: Option<PendingSwap> = None;
    let mut pending_edit: Option<edits::Pending> = None;
    let mut queued_edits = std::collections::VecDeque::new();
    let mut waiting: Vec<(api::Reply, bool)> = Vec::new(); // SetSettings answered once applied
    // (clock time, frames skipped before, latest frame start in the second before)
    let mut screens_changed_at: Option<(f64, u64, f64)> = None;
    let mut visual_check: Option<core::check::VisualTask> = None;
    let save = settings_writer(settings_path.clone());
    let live_api = api.as_ref().map(|(a, _)| a.clone()); // events, while Settings may move the server
    let cpu = cpu_time::ProcessTime::now();
    let started = Instant::now();
    // Keep the distributions for the most recent 36,000 frames. A finite benchmark only needs
    // its own samples. A full-day booth session must not retain every timing for every frame.
    let mut air_mark: Option<String> = None;
    let mut frames_done: usize = 0;
    // Unlike the bounded percentile window, keep the worst stalls of the
    // entire run, with real start times even when the rate changes or skips.
    let mut slowest = [(0.0, 0.0); 3];
    let (mut work, mut late_ms) = (TimingHistory::default(), TimingHistory::default());
    // per frame: the NDI readback (submit to data in hand), handing the frames to NDI, and how
    // long after its due time the frame was handed over
    let (mut readback_ms, mut send_ms, mut out_ms) = (TimingHistory::default(), TimingHistory::default(), TimingHistory::default());
    let mut out_window = TimingHistory::default();
    let mut preview_frames = 0u64; // written for the operator app, which redraws each one
    let mut next_advance = advance;
    let (mut visited, mut current) = (1usize, 0usize); // presentations shown, index in `matching`
    let (mut window, mut next_report, mut skipped_before) = (TimingHistory::default(), report_every, 0u64);
    let mut snapshot_at = vec![advance + 0.12, advance + 1.5];
    let mut outputs = ndi_outputs(&mut targets, &ndi_out);
    let mut next_output_sample = 0;
    let mut last_service = cue.live_rundown().map(str::to_owned);
    // A successful automatic retake needs a confirmation in this run, too.
    let mut checkpoint_due = last_service.is_some();
    let mut assistant = core::help::Assistant::default();
    let mut apply_update = None; // the operator chose "Restart to update"
    // SetupInfo now (a macro: what it reads changes while running)
    macro_rules! setup_now {
        ($local:expr) => {
            api::pb::SetupInfo {
                update: (!cfg!(target_os = "macos") || updates.installed()).then(|| updates.to_pb()),
                ndi_firewall: ndi_firewall.load(std::sync::atomic::Ordering::Relaxed),
                ..setup_info(
                    &stored,
                    $local,
                    &cue,
                    &learned.borrow(),
                    &propresenter,
                    &lib.screens,
                    api.as_ref().map(|(_, s)| s.addr),
                )
            }
        };
    }
    #[cfg(target_os = "macos")]
    let mut presentation = None;
    // Something starts this core again when it ends: the supervisor, or the Mac app.
    let restarts = flag("--supervised") || flag("--desktop");
    if restarts {
        let frame_thread = std::thread::current().id();
        let report = std::panic::take_hook();
        std::panic::set_hook(Box::new(move |info| {
            report(info);
            // Unwinding would wait for decoder threads and a graphics device that may be lost.
            if std::thread::current().id() == frame_thread {
                std::thread::sleep(std::time::Duration::from_millis(250)); // the store writer ends its save
                core::system::abandon();
            }
        }));
    }
    let watch = restarts.then(core::system::watch_frames);
    loop {
        if let Some(frames) = &watch { frames.fetch_add(1, std::sync::atomic::Ordering::Relaxed); }
        let due_frame = clock.next_frame();
        let (n, t) = clock.tick();
        let missed_deadlines = n - due_frame;
        let closing = (seconds > 0.0 && t >= seconds)
            || apply_update.is_some()
            || quit.load(std::sync::atomic::Ordering::Relaxed);
        // Clearing recovery points writes the final rundown. Drain accepted
        // saves first so shutdown cannot put an earlier document back on disk.
        if closing && pending_edit.is_none() && queued_edits.is_empty()
            && !pending_swap.as_ref().is_some_and(|swap| swap.restore)
        {
            break;
        }
        late_ms.push(clock.lateness(n).as_secs_f64() * 1e3);
        let w = Instant::now();
        let mut changed = false;
        // an editor's Apply (a look, a stage layout, a slide's elements): its frames are counted after
        let mut editor_change: Option<String> = None;
        let publish = |events: Vec<core::cue::Event>, changed: &mut bool| {
            *changed |= !events.is_empty();
            for e in events {
                if let Some(api) = &live_api {
                    api.live(core::control::event(e));
                }
            }
        };
        if advance > 0.0 && t >= next_advance {
            // The test autopilot owns a presentation, not a rundown. At its last
            // enabled slide restart it, or move to the next match in soak mode.
            let command = if cue.show.enabled_from(cue.show.index as isize + 1, 1).is_none() {
                if soak {
                    current = (current + 1) % matching.len();
                }
                visited += 1;
                Command::GoSlide {
                    presentation_id: matching[current].clone(),
                    index: 0,
                    item: None,
                }
            } else {
                Command::Next
            };
            match cue.apply(command, t) {
                Ok(events) => publish(events, &mut changed),
                Err(e) => eprintln!("autopilot: {e}"),
            }
            next_advance += advance;
        }
        if media_sync.tick(cue.confirmed_rundown(), &docs, &own_queue, &imports, booth_access.as_ref()) {
            media_shelf_changed(live_api.clone());
        }
        canva_sync.tick(&docs, &decks, &own_queue, &imports, rate, booth_access.as_ref());
        if music_asked.is_none_or(|at| at.elapsed() >= std::time::Duration::from_secs(60)) {
            music_asked = Some(Instant::now());
            let docs = docs.clone();
            let _ = std::thread::Builder::new().name("music prepare".into()).spawn(move || core::system::awaited_work(|| core::music::prepare(&docs)));
        }
        let commands_from = Instant::now();
        loop {
            use api::{library::error, pb::ErrorCode};
            use edits::Change;

            // A private snapshot is not a receipt. Publish a successful commit on this
            // thread, together with its sequenced events and before replying to the editor.
            if let Some((pending, answer)) = edits::Pending::poll(&mut pending_edit) {
                if answer.is_ok() {
                    if let Some(task) = &visual_check { task.yield_to_show(); }
                    let display = !matches!(pending.change, Change::Documents { .. });
                    match pending.change {
                        Change::Documents { command, mut next, mut events } => {
                            let edit = *command;
                            for id in &pending.progress {
                                next.follow_progress(&docs, id, &mut events);
                            }
                            next.screens = docs.screens.clone();
                            docs = next;
                            if let Some(access) = &booth_access { access.update_originals(&docs); }
                            if let Some(api) = &live_api { api.library(&docs, events); }
                            if let api::Command::EditPresentation(e) = &edit
                                && e.ops.iter().any(|o| {
                                    matches!(
                                        o.op,
                                        Some(api::pb::presentation_op::Op::SetSlideElements(_))
                                    )
                                })
                            {
                                editor_change = Some(format!("slide elements of {}", e.id));
                            }
                            if let api::Command::EditPlaylist(e) = &edit {
                                cue.playlist_edited(&e.id, &e.ops);
                            }
                            if let Some(p) = &prep {
                                for job in core::prep::jobs_after(&edit, &docs) {
                                    let _ = p.send(job);
                                }
                            }
                            cue.commit_docs(docs.clone(), &edit);
                            if matches!(
                                edit,
                                api::Command::EditTemplate(_) | api::Command::EditRundown(_) | api::Command::EditPresentation(_)
                            ) {
                                cue.rundown_edited(); // keep the live card and find the next enabled one
                                if let api::Command::EditRundown(e) = &edit && e.apply_countdown.is_some()
                                    && cue.accepts_countdown_target(e)
                                {
                                    cue.apply_saved_countdown(t);
                                }
                            }
                            if let api::Command::RenameLook(rename) = &edit {
                                let to = rename.to.trim();
                                cue.rename_look(&rename.from, to);
                                if stored.rename_look(&rename.from, to) {
                                    settings.rename_look(&rename.from, to);
                                    let _ = save.send((stored.clone(), None));
                                }
                            }
                            if let api::Command::RenameStageLayout(rename) = &edit {
                                let to = rename.to.trim();
                                cue.rename_stage_layout(&rename.from, to);
                                learned.borrow_mut().rename_stage_layout(&rename.from, to);
                                if stored.rename_stage_layout(&rename.from, to) {
                                    settings.rename_stage_layout(&rename.from, to);
                                    let _ = save.send((stored.clone(), None));
                                }
                            }
                            cache.forget_slides();
                        }
                        Change::Duplicate(look, stage) => {
                            let mut next = stage_now(&cue, &lib);
                            next.looks.push(*look);
                            next.stage_layouts.extend(stage.map(|v| *v));
                            docs.looks = std::sync::Arc::new(next.looks.iter().map(|l| l.name.clone()).collect());
                            docs.stage_layouts = std::sync::Arc::new(next.stage_layouts.iter().map(|l| l.name.clone()).collect());
                            lib = std::sync::Arc::new(next);
                            cue.update_display(lib.clone(), docs.clone());
                            if let Some(api) = &live_api { api.reload(&docs); }
                        }
                        Change::Display(look, stage) => {
                            editor_change = Some(format!("display preset {}", look.name));
                            cue.edit_look(*look);
                            if let Some(stage) = stage { cue.edit_stage_layout(*stage); }
                            cache.forget_slides();
                        }
                        Change::Look(look) => {
                            editor_change = Some(format!("look {}", look.name));
                            cue.edit_look(*look);
                            cache.forget_slides();
                        }
                        Change::Stage(layout) => {
                            editor_change = Some(format!("stage layout {}", layout.name));
                            cue.edit_stage_layout(*layout);
                        }
                        Change::Backgrounds(list) => {
                            let mut next = stage_now(&cue, &lib);
                            next.backgrounds = list;
                            lib = std::sync::Arc::new(next);
                            cue.update_display(lib.clone(), docs.clone());
                        }
                    }
                    if display && let Some(api) = &live_api {
                        api.event(api::pb::event::Kind::DisplayConfigurationChanged(api::pb::Empty {}));
                    }
                    changed = true;
                }
                // Never let an older progress-only snapshot overwrite the edit on disk.
                if let Some((saves, _)) = &store_link {
                    for id in pending.progress {
                        let _ = saves.send(core::persist::rundown(&docs, &id));
                    }
                }
                let _ = pending.reply.send(answer);
            }
            // Serialize edits in arrival order. A slow drive must never hold up
            // an emergency clear, a take, a preview or the rest of this frame.
            let queued = if pending_edit.is_none() { queued_edits.pop_front() } else { None };
            // Finish accepted edits, but do not take a new slide after
            // acknowledging a restart earlier in this same frame.
            let Some((command, reply)) = queued.or_else(|| if closing || apply_update.is_some() {
                None
            } else { commands.try_recv().ok() }) else { break };
            if pending_swap.as_ref().is_some_and(|swap| edits::changes_library(&command, swap.restore)) {
                let _ = reply.send(Err(error(ErrorCode::Rejected,
                    "The library is being replaced. Try again after it finishes.")));
                continue;
            }
            if pending_edit.is_some() && edits::changes_library(&command, true) {
                queued_edits.push_back((command, reply));
                continue;
            }
            // A command can arrive in the same frame as the check reply.
            changed |= cache.refresh_checked(&cue.show, t, &mut r);
            let command = match command {
                api::Command::PresetHistory(id) => {
                    if id.is_empty() || id.len() > 512 || !cue.show.looks().any(|(look, _)| look.id == id) {
                        let _ = reply.send(Err(error(ErrorCode::NotFound, "Choose an existing preset.")));
                    } else if let Some((saves, _)) = &store_link {
                        let _ = saves.send(core::persist::Save::PresetHistory(id, reply));
                    } else {
                        let _ = reply.send(Ok(api::Answer::DisplayPresets(Default::default())));
                    }
                    continue;
                }
                api::Command::EditPlanSong(edit) => {
                    if !cue.show.cleared && cue.show.presentation.id == edit.id {
                        let _ = reply.send(Err(error(ErrorCode::Rejected, "Lagu sedang tayang. Simpan setelah lagu selesai.")));
                        continue;
                    }
                    api::Command::EditPresentation(edit)
                }
                other => other,
            };
            if let api::Command::AskHelp { ask, answers } = command {
                // the assistant answers on its own thread from a copy of what it may read
                let facts = core::help::facts(
                    &cue,
                    &lib,
                    &outputs,
                    &settings,
                    device_out.is_some(),
                    !cache.sounding(&cue.show).is_empty(),
                    t,
                );
                let world = core::help::world(
                    &cue,
                    &lib,
                    &docs,
                    facts,
                    api.as_ref().map(|(a, _)| a),
                    stored.to_pb(false),
                    t,
                );
                assistant.ask(ask, answers, world);
                let _ = reply.send(Ok(api::done(0)));
                continue;
            }
            if matches!(command, api::Command::ListMedia { local: false }) {
                let _ = reply.send(Err(error(ErrorCode::Rejected, "open the media library on the core computer")));
                continue;
            }
            if matches!(command, api::Command::ListMedia { .. } | api::Command::SetMediaCollection(_)) {
                let edit = if let api::Command::SetMediaCollection(e) = command { Some(e) } else { None };
                let updates = live_api.clone();
                let dir = imports.join("media");
                let music_dir = imports.join("music");
                let docs = docs.clone();
                let stage = lib.clone();
                let collections = media_collections.clone();
                media_shelf.submit(reply, move || {
                    let mut assets = core::import::media_shelf(&dir, &docs, &stage.media_playlists);
                    if let Some(edit) = edit {
                        collections.set(edit, &assets).map_err(|e| error(ErrorCode::Rejected, e.to_string()))?;
                        media_shelf_changed(updates);
                    }
                    collections.populate(&mut assets);
                    Ok(api::Answer::MediaShelf(api::pb::MediaShelf { assets, music: core::import::music_shelf(&music_dir, &docs) }))
                });
                continue;
            }
            if let api::Command::ListPlanAttachments(card) = command {
                let items = saved_attachment_items(&docs, &card.document_id)
                    .filter(|ids| card.item_id.is_empty() || ids.contains(&card.item_id));
                let (Some(access), Some(items)) = (booth_access.clone(), items) else {
                    let _ = reply.send(Err(error(ErrorCode::NotFound, "The saved card is unavailable")));
                    continue;
                };
                std::thread::spawn(move || {
                    core::system::awaited_thread();
                    let _ = reply.send(access.list_plan_attachments(&card, items).map(api::Answer::PlanAttachments)
                        .map_err(|_| error(ErrorCode::Rejected, "The attachment list is unavailable")));
                });
                continue;
            }
            if let api::Command::ImportPlanAttachment(request, progress) = command {
                let Some(access) = booth_access.as_ref()
                    .filter(|_| request.card.as_ref().is_some_and(|card| saved_attachment_card(&docs, card))).cloned() else {
                        let _ = reply.send(Err(error(ErrorCode::NotFound, "The saved card is unavailable")));
                        continue;
                    };
                use std::sync::atomic::Ordering;
                if attachment_importing.swap(true, Ordering::AcqRel) {
                    let _ = reply.send(Err(error(ErrorCode::Rejected, "Another attachment is being prepared")));
                    continue;
                }
                let queue = own_queue.clone();
                let imports = imports.clone();
                let busy = attachment_importing.clone();
                let system_fonts = flag("--system-fonts");
                let library = docs.clone();
                let updates = live_api.clone();
                let worker = std::thread::Builder::new().name("prepare myPlan attachment".into()).spawn(move || {
                    let result = core::system::awaited_work(|| {
                        if !request.image_slides.is_empty() {
                            if request.image_slides.len() > 100 || !request.attachment_id.is_empty() || !request.version.is_empty() {
                                return Err(error(ErrorCode::Rejected, "Select up to 100 images on the same card."));
                            }
                            let mut files = Vec::with_capacity(request.image_slides.len());
                            for image in &request.image_slides {
                                let file = api::pb::ImportPlanAttachment {
                                    card: request.card.clone(), attachment_id: image.id.clone(),
                                    version: image.version.clone(), ..Default::default()
                                };
                                files.push(access.plan_attachment_to_import(&file)
                                    .map_err(|_| error(ErrorCode::Rejected, "Check the image versions received at the booth."))?);
                            }
                            let deck_id = core::import::plan_images_id(&request.image_slides);
                            if let Some(entry) = library.presentation(&deck_id) {
                                return Ok(api::Answer::DeckImported(core::import::deck_result(&entry.doc, entry.revision, Vec::new())));
                            }
                            return core::import::plan_images(&queue, &files, deck_id, request.image_title, &imports)
                                .inspect(|_| media_shelf_changed(updates)).map(api::Answer::DeckImported)
                                .map_err(|e| error(ErrorCode::Rejected, e));
                        }
                        let (file, path) = access.plan_attachment_to_import(&request).map_err(|e|
                            error(ErrorCode::Rejected, format!("The verified attachment is unavailable: {e}")))?;
                        if matches!(file.mime.as_str(), "application/pdf" | "application/vnd.openxmlformats-officedocument.presentationml.presentation") {
                            // Edits rotate the attachment version, not the presentation on the rundown.
                            let id = core::import::attachment_deck_id(&file);
                            return if let Some(entry) = library.presentation(&id) {
                                Ok(api::Answer::DeckImported(core::import::deck_result(&entry.doc, entry.revision, Vec::new())))
                            } else {
                                core::import::plan_deck(&queue, &path, &file, system_fonts, &imports, &progress)
                                    .map(api::Answer::DeckImported).map_err(|e| error(ErrorCode::Rejected, e))
                            };
                        }
                        core::import::copy_attachment(&path, &file.name, &imports.join("media"))
                            .inspect(|_| media_shelf_changed(updates))
                            .map(|id| api::Answer::Done(api::pb::Done { id, ..Default::default() }))
                            .map_err(|e| error(ErrorCode::Rejected, e))
                    });
                    busy.store(false, Ordering::Release);
                    let _ = reply.send(result);
                });
                if worker.is_err() { attachment_importing.store(false, Ordering::Release); }
                continue;
            }
            if let api::Command::ImportMedia(m, progress) = command {
                let access = booth_access.clone();
                let dir = imports.join(if m.music { "music" } else { "media" });
                let updates = live_api.clone();
                media_copies.submit(reply, move || {
                    if !m.drive_url.is_empty() || !m.drive_kind.is_empty() || !m.canva_url.is_empty()
                        || !m.canva_package.is_empty() || m.canva_page != 0 || m.canva_video || !m.upload.is_empty() {
                        let answer = core::import::import_remote_media(&m, access.as_deref(), &dir, &progress)
                            .map_err(|e| error(ErrorCode::Rejected, e))?;
                        if matches!(answer, api::Answer::Done(_)) { media_shelf_changed(updates); }
                        return Ok(answer);
                    }
                    let path = std::path::Path::new(&m.path);
                    if m.music {
                        if m.background || !engine::model::is_soundtrack(&m.path) {
                            return Err(error(ErrorCode::NotFound, "Select an audio file."));
                        }
                        core::sound::probe(path).map_err(|e| error(ErrorCode::NotFound, e))?;
                    } else if !engine::model::is_picture(&m.path) && !engine::model::is_video(&m.path) {
                        return Err(error(ErrorCode::Rejected, "Select a picture or video. Import PDF and PowerPoint files in Presentations."));
                    }
                    let dir = if m.background { dir.join("backgrounds") } else { dir };
                    let id = core::import::copy_media(path, &dir).map_err(|e| error(ErrorCode::NotFound, e))?;
                    if m.background { core::song_scenes::register(std::path::Path::new(&id)); }
                    media_shelf_changed(updates);
                    Ok(api::Answer::Done(api::pb::Done { id, ..Default::default() }))
                });
                continue;
            }
            let ask = match command {
                api::Command::RenderOutput(request) => Ok(core::draft_output::Ask::Output {
                    request: Box::new(request),
                    stage_fallback: cue.show.stage_fallback_screen().map(|s| s.id.clone()),
                }),
                api::Command::RenderBackground(request) => Ok(core::draft_output::Ask::Background {
                    on_air: cue.show.shows_background(&request.path), ask: request }),
                command => Err(command),
            };
            let command = match ask { Err(command) => command, Ok(ask) => {
                let job = core::draft_output::Job { ask, screens: lib.screens.clone(), backgrounds: lib.backgrounds.clone(), reply };
                if let Err(unavailable) = draft_output.try_send(job) {
                    use std::sync::mpsc::TrySendError::{Disconnected, Full};
                    let (Full(job) | Disconnected(job)) = unavailable;
                    let _ = job.reply.send(Err(error(ErrorCode::Rejected, "Preview is busy. Try again.")));
                }
                continue;
            } };
            if let api::Command::MediaPoster { request, local } = command {
                let picture = !request.motion && std::path::Path::new(&request.path)
                    .extension().and_then(|s| s.to_str()).is_some_and(|s|
                        matches!(s.to_ascii_lowercase().as_str(), "jpg" | "jpeg" | "png" | "webp" | "gif" | "bmp"));
                if !local || !(picture || core::videos::is_video(&request.path)) {
                    let _ = reply.send(Err(error(ErrorCode::Rejected, "Select a local picture or video.")));
                } else if let Err(unavailable) = media_posters.try_send((request, reply)) {
                    use std::sync::mpsc::TrySendError::{Disconnected, Full};
                    let (Full((_, reply)) | Disconnected((_, reply))) = unavailable;
                    let _ = reply.send(Err(error(ErrorCode::Rejected, "Preview is busy. Try again.")));
                }
                continue;
            }
            if let api::Command::ReviewLyrics { check, draft } = command {
                let work = match draft {
                    Some(p) => Some((std::sync::Arc::new(api::convert::presentation_back(&p)), 0)),
                    None => docs.presentation(&check.presentation_id).map(|e| (e.doc.clone(), e.revision)),
                };
                if let (Some((doc, revision)), Some(worker)) = (work, &lyric_review) {
                    if !matches!(doc.library.as_str(), "Song" | "SING") || doc.bible_reference.is_some() {
                        let _ = reply.send(Err(error(ErrorCode::BadRequest, "Select a song.")));
                    } else if let Err(unavailable) = worker.try_send((doc, revision, check, reply)) {
                        use std::sync::mpsc::TrySendError::{Disconnected, Full};
                        let (Full((_, _, _, reply)) | Disconnected((_, _, _, reply))) = unavailable;
                        let _ = reply.send(Err(error(ErrorCode::Rejected, "The lyric checker is busy. Try again.")));
                    }
                } else {
                    let _ = reply.send(Err(error(ErrorCode::NotFound, "The song is unavailable.")));
                }
                continue;
            }
            if let api::Command::FontSamples(request) = command {
                if let Err(unavailable) = font_samples.try_send((request, reply)) {
                    use std::sync::mpsc::TrySendError::{Disconnected, Full};
                    let (Full((_, reply)) | Disconnected((_, reply))) = unavailable;
                    let _ = reply.send(Err(error(ErrorCode::Rejected, "Font samples are busy. Try again.")));
                }
                continue;
            }
            if let api::Command::FindControllers { client, learn } = command {
                core::controllers::learning(client, learn);
                if reply.is_closed() { continue; }
                std::thread::spawn(move || { let _ = reply.send(Ok(api::Answer::Controllers(core::controllers::find()))); });
                continue;
            }
            if let api::Command::FindCameras = command {
                std::thread::spawn(move || {
                    core::system::awaited_thread();
                    let _ = reply.send(Ok(api::Answer::Cameras(core::cameras::find())));
                });
                continue;
            }
            if let api::Command::InspectMusicLink(url) = command {
                std::thread::spawn(move || {
                    core::system::awaited_thread();
                    let t = std::time::Instant::now();
                    let found = core::music::inspect(&url);
                    match &found {
                        Ok(tracks) => println!("music link: {} songs in {:.1} s", tracks.len(), t.elapsed().as_secs_f64()),
                        Err(e) => eprintln!("music link not opened after {:.1} s: {url}: {e}", t.elapsed().as_secs_f64()),
                    }
                    let _ = reply.send(found
                        .map(|tracks| api::Answer::MusicLink(api::pb::MusicLink { tracks }))
                        .map_err(|e| error(ErrorCode::Rejected, e)));
                });
                continue;
            }
            if let api::Command::GetDeckPage(request) = command {
                let current = request.changes.as_ref().and_then(|d| docs.presentation(&d.source_id)).cloned();
                let imports = imports.clone();
                let system_fonts = flag("--system-fonts");
                decks.submit(reply, move || core::import::preview_page(&imports, request, current, system_fonts)
                    .map(api::Answer::DeckPage).map_err(|e| error(ErrorCode::Rejected, e)));
                continue;
            }
            if let api::Command::ImportDeck(mut i, progress) = command {
                if i.refresh_canva {
                    canva_sync.request(&docs, i, reply, progress);
                    continue;
                }
                if !i.source_id.is_empty() {
                    let Some(deck) = docs.presentation(&i.source_id).and_then(|p| p.doc.deck.as_ref())
                        .filter(|deck| deck.editable_source && i.path.is_empty() && i.library == "PPT") else {
                        let _ = reply.send(Err(error(ErrorCode::Rejected, "Reimport the original PowerPoint first.")));
                        continue;
                    };
                    i.path = deck.file.clone(); // only the display name. The worker resolves the cached source by ID.
                }
                core::import::submit_deck(
                    &decks, own_queue.clone(),
                    i, progress, docs.clone(), rate,
                    flag("--system-fonts"),
                    imports.clone(),
                    booth_access.clone(),
                    reply,
                );
                continue; // its own thread answers, after saving the deck as an edit
            }
            if let api::Command::FitSavedLyrics(mut request) = command {
                let work = match request.draft.take() {
                    Some(draft) if request.base_revision == 0 => Some((std::sync::Arc::new(api::convert::presentation_back(&draft)), 0)),
                    Some(_) => None,
                    None => docs.presentation(&request.presentation_id).map(|e| (e.doc.clone(), e.revision)),
                };
                let Some((doc, revision)) = work else {
                    let _ = reply.send(Err(error(ErrorCode::NotFound, "The song was removed.")));
                    continue;
                };
                if !matches!(doc.library.as_str(), "Song" | "SING") || doc.bible_reference.is_some() {
                    let _ = reply.send(Err(error(ErrorCode::BadRequest, "Select a song from the Song library.")));
                    continue;
                }
                if request.base_revision != 0 && request.base_revision != revision {
                    let mut e = error(ErrorCode::StaleRevision, "The song changed. Preview the slide breaks again.");
                    e.current_revision = revision;
                    let _ = reply.send(Err(e));
                    continue;
                }
                let (_, auto) = auto_looks(&cue);
                let _ = editors.send(core::editors::Job::FitSaved {
                    request,
                    doc,
                    revision,
                    stage: stage_now(&cue, &lib),
                    auto,
                    queue: own_queue.clone(),
                    reply,
                });
                continue;
            }
            // where looks apply, fonts, line fit: the editors' thread answers
            if matches!(command, api::Command::GetUsage | api::Command::FitText(_) | api::Command::ReflowSong(_) | api::Command::FitScripture(_)) {
                let (looks, auto) = auto_looks(&cue);
                let job = match command {
                    api::Command::FitText(fit) => core::editors::Job::Fit {
                        screens: if fit.verse.is_some() { lib.screens.clone() } else { Vec::new() },
                        docs: docs.clone(),
                        looks,
                        auto,
                        fit,
                        reply,
                    },
                    api::Command::ReflowSong(song) => core::editors::Job::Reflow {
                        song,
                        stage: stage_now(&cue, &lib),
                        auto,
                        reply,
                    },
                    api::Command::FitScripture(presentation) => core::editors::Job::Scripture {
                        presentation, stage: stage_now(&cue, &lib), auto, reply,
                    },
                    _ => core::editors::Job::Usage {
                        docs: docs.clone(),
                        looks,
                        auto,
                        fonts: editor_fonts(&cue),
                        props: lib
                            .props
                            .iter()
                            .filter_map(|p| match p.slides_in_order().as_slice() {
                                [s] => s.elements.iter().find_map(|e| match e {
                                    engine::model::Element::Image { rect, path, .. } => {
                                        Some((p.name.clone(), path.clone(), *rect))
                                    }
                                    _ => None,
                                }),
                                _ => None,
                            })
                            .collect(),
                        reply,
                    },
                };
                let _ = editors.send(job);
                continue;
            }
            if let api::Command::CheckRundownFiles(c) = command {
                core::check::queue_file_check(docs.clone(), c.playlist_id, cache.checked.clone(), reply);
                continue;
            }
            if let api::Command::CheckPlaylist(c) = command {
                if (c.background && cue.show.anything_on_air(t)) ||
                    visual_check.as_ref().is_some_and(core::check::VisualTask::running)
                {
                    let _ = reply.send(Err(core::check::deferred()));
                } else {
                    visual_check = core::check::spawn(
                        stage_now(&cue, &lib),
                        docs.clone(),
                        c,
                        &cue.show,
                        flag("--system-fonts"),
                        cache.checked.clone(),
                        reply,
                    );
                }
                continue; // its own thread answers
            }
            // system health answers from its own thread; fixes only for this computer's operator
            let command = match command {
                api::Command::TestSignal { local, screen_id } => {
                    if !local || cue.live_rundown().is_some() || cue.show.anything_on_air(t) {
                        let _ = reply.send(Err(error(ErrorCode::Rejected, "Test the preview locally before going live.")));
                    } else {
                        let _ = health.send(core::studio::Msg::TestSignal { screen_id, reply });
                    }
                    continue;
                }
                api::Command::GetHealth { recheck, program_return } => {
                    let _ = health.send(core::studio::Msg::Get { recheck, program_return, reply });
                    continue;
                }
                api::Command::ApplyFixes { local: false, .. }
                | api::Command::UndoFix { local: false, .. } => {
                    let _ = reply.send(Err(error(
                        ErrorCode::Rejected,
                        "fixes run only from the computer that runs the core",
                    )));
                    continue;
                }
                api::Command::ApplyFixes { fixes, local: true } => {
                    let _ = health.send(core::studio::Msg::Apply { fixes, reply });
                    continue;
                }
                api::Command::UndoFix { id, local: true } => {
                    let _ = health.send(core::studio::Msg::Undo { id, reply });
                    continue;
                }
                command => command,
            };
            // a prepared song waits while it is on air: the screens never change under the operator
            if let api::Command::Prepared(p) = &command
                && !cue.show.cleared
                && cue.show.presentation.id == p.id
            {
                held_back.push((command, reply));
                continue;
            }
            let live = match &command {
                api::Command::Live(c) => Some(core::flight::command(c)),
                _ => None,
            };
            let result = match command {
                api::Command::Live(c) => core::control::live(c)
                    .map_err(|e| error(ErrorCode::BadRequest, e))
                    .and_then(|c| {
                        // A skip changes progress and Stage's next card without
                        // emitting a slide change or restarting the current cue.
                        use api::pb::segment_control::Action as Control;
                        let marks = matches!(&c, core::cue::Command::SegmentControl(s) if
                            matches!(s.action(), Control::SkipItems | Control::RestoreItems));
                        let visibility = matches!(&c, core::cue::Command::SetOutputVisible { .. });
                        let events = cue.apply(c, t).map_err(|e| {
                            let code = match e.as_str() {
                                core::cue::STALE_TARGET | core::cue::STALE_GRAPHIC => ErrorCode::StaleRevision,
                                _ => ErrorCode::Rejected,
                            };
                            error(code, e)
                        })?;
                        changed |= marks;
                        checkpoint_due |= visibility;
                        Ok(events)
                    })
                    .map(|events| publish(events, &mut changed))
                    .map(|()| api::Answer::Done(api::pb::Done {
                        live_frame: Some(n),
                        ..Default::default()
                    })),
                api::Command::Diagnose(d) => {
                    let facts = core::help::facts(
                        &cue,
                        &lib,
                        &outputs,
                        &settings,
                        device_out.is_some(),
                        !cache.sounding(&cue.show).is_empty(),
                        t,
                    );
                    Ok(api::Answer::Diagnosis(core::help::diagnose(
                        d.symptom(),
                        &facts,
                        &stored.to_pb(false),
                    )))
                }
                api::Command::DisconnectLaptop => {
                    core::laptop::input().disconnect();
                    Ok(api::done(0))
                }
                api::Command::PlayTestTone => match &device_out {
                    Some(_) => {
                        let tone = audio::Source::tone(1000.0, -18.0, 2.0);
                        sound
                            .mixer
                            .play(tone, t, vec![audio::Route::to(device_mix)]); // the device only, not NDI
                        Ok(api::done(0))
                    }
                    None => Err(error(
                        ErrorCode::Rejected,
                        "no audio device is set up or connected",
                    )),
                },
                api::Command::SetPreviews { local: false, .. } => Err(error(
                    ErrorCode::Rejected,
                    "previews are shared memory: only for programs on the computer that runs the core",
                )),
                api::Command::SetPreviews {
                    client,
                    previews: asked,
                    local: true,
                } => {
                    let screens: Vec<&Screen> = targets.iter().map(|t| &t.screen).collect();
                    look_ahead = true;
                    previews
                        .set(client, &asked.previews, &screens, &r)
                        .map(api::Answer::Previews)
                        .map_err(|e| error(ErrorCode::BadRequest, e))
                }
                api::Command::GetSetup { local } => {
                    answer_setup(
                        reply,
                        setup_now!(local),
                        store_at.as_ref().map(|s| s.1.clone()),
                    );
                    continue;
                }
                api::Command::SetSettings { local: false, .. }
                | api::Command::NewToken { local: false } => Err(error(
                    ErrorCode::Rejected,
                    "settings change only on the computer that runs the core",
                )),
                api::Command::SetSettings {
                    settings: asked,
                    local: true,
                } => {
                    let next = stored
                        .from_pb(&asked)
                        .map_err(|e| error(ErrorCode::BadRequest, e))
                        .and_then(|next| {
                            let startup = (next.start_at_sign_in != stored.start_at_sign_in)
                                .then_some(next.start_at_sign_in);
                            let apply_startup = move || {
                                startup.map_or(Ok(()), core::system::set_start_at_sign_in)
                            };
                            // A rejected address must leave the Windows sign-in entry untouched.
                            let Some((_api, server)) =
                                api.as_mut().filter(|_| next.api.listen != stored.api.listen)
                            else {
                                apply_startup().map_err(|e| error(ErrorCode::Rejected, e))?;
                                return Ok(next);
                            };
                            let addr: std::net::SocketAddr =
                                next.api.listen.parse().map_err(|e| {
                                    error(ErrorCode::BadRequest, format!("api.listen: {e}"))
                                })?;
                            let was = server.addr;
                            match server.rebind_with(addr, apply_startup) {
                                Ok(at) => {
                                    println!("api: ws://{at}/api (moved from {was})");
                                    #[cfg(unix)]
                                    if let Some(owner) = &desktop {
                                        owner.publish(at, _api.session());
                                    }
                                    if let Some(access) = &booth_access {
                                        access.set_endpoint(at);
                                    }
                                    Ok(next)
                                }
                                Err(e) if e.kind() == std::io::ErrorKind::Other => {
                                    Err(error(ErrorCode::Rejected, e.to_string()))
                                }
                                Err(e) => Err(error(
                                    ErrorCode::Rejected,
                                    format!(
                                        "the API cannot listen on {addr}: {e}; it stays on {was}"
                                    ),
                                )),
                            }
                        });
                    match next {
                        Ok(next) => {
                            // sound: a changed device opens again on a helper thread; NDI sound
                            // starts or stops with the next block
                            let reopen = (
                                &next.audio.output,
                                &next.audio.channels,
                                next.audio.delay_ms,
                            ) != (
                                &settings.audio.output,
                                &settings.audio.channels,
                                settings.audio.delay_ms,
                            );
                            let ndi_sound = next.audio.ndi != settings.audio.ndi;
                            settings.audio = next.audio.clone();
                            device_gain = 10f32.powf(settings.audio.gain_db / 20.0);
                            if (&next.studio, &next.audio.output)
                                != (&stored.studio, &stored.audio.output)
                            {
                                let _ = health.send(core::studio::Msg::Config(
                                    core::studio::Config::new(&next),
                                ));
                            }
                            if reopen {
                                device_generation += 1;
                                open_device(device_generation, settings.device_config());
                            }
                            if ndi_sound {
                                route_sound(
                                    &mut targets,
                                    &mut sound,
                                    &mut ndi_mix,
                                    device_mix,
                                    settings.audio.ndi,
                                );
                            }
                            // the automatic look and stage layouts apply at once
                            if serde_json::to_value(&next.auto).ok()
                                != serde_json::to_value(&settings.auto).ok()
                            {
                                settings.auto = next.auto.clone();
                                cue.show.auto = std::sync::Arc::new(learned.borrow().clone().with(
                                    &settings.auto,
                                    cue.show.look_names(),
                                    cue.show.stage_names(),
                                ));
                                if let Some(task) = &visual_check {
                                    task.yield_to_show();
                                }
                                if let Some((api, _)) = &api {
                                    api.event(api::pb::event::Kind::DisplayConfigurationChanged(api::pb::Empty {}));
                                }
                            }
                            // backups: the store thread takes the new folder and count
                            if (&next.backup.dir, next.backup.keep)
                                != (&stored.backup.dir, stored.backup.keep)
                            {
                                settings.backup = next.backup.clone();
                                if let (Some((path, backups, keep)), Some((saves, _))) =
                                    (&mut store_at, &store_link)
                                {
                                    (*backups, *keep) =
                                        (settings.backup_dir(path), settings.backup.keep);
                                    let _ = saves
                                        .send(core::persist::Save::Backups(backups.clone(), *keep));
                                }
                            }
                            updates.set_settings(next.update.clone());
                            // the frame rate and the outputs change between frames, below
                            let new_rate = next.rate() != stored.rate();
                            if new_rate {
                                pending_rate = Some(next.rate());
                            }
                            if new_rate || next.screens != stored.screens || (reviewing && stored.first_run && !next.first_run) {
                                pending_screens =
                                    Some(screens_for(&next, &library_screens, next.rate()));
                            }
                            settings.screens = next.screens.clone();
                            settings.frame_rate = next.frame_rate.clone();
                            settings.api.listen = next.api.listen.clone();
                            settings.operator = next.operator.clone();
                            settings.standby_picture = next.standby_picture.clone();
                            cue.show.standby_picture = Some(next.standby_picture.clone()).filter(|p| !p.is_empty());
                            cache.stage_indonesian = settings.operator.language == "id";
                            if next.controllers != stored.controllers { core::controllers::set(&next.controllers, &press); }
                            if next.cameras != stored.cameras {
                                core::cameras::set(&next.cameras);
                                if let Some((api, _)) = &api {
                                    api.event(api::pb::event::Kind::DisplayConfigurationChanged(api::pb::Empty {}));
                                }
                            }
                            stored = next;
                            if pending_rate.is_some() || pending_screens.is_some() {
                                waiting.push((reply, true));
                                continue; // written and answered once applied
                            }
                            let info = setup_now!(true);
                            let _ = save.send((
                                stored.clone(),
                                Some((reply, info, store_at.as_ref().map(|s| s.1.clone()))),
                            ));
                            continue;
                        }
                        Err(e) => Err(e),
                    }
                }
                api::Command::NewToken { local: true } => {
                    stored.api.token = api::new_token();
                    if let Some((api, _)) = &api {
                        api.set_token(Some(stored.api.token.clone())); // programs elsewhere must connect again
                    }
                    settings.api.token = stored.api.token.clone();
                    let info = setup_now!(true);
                    let _ = save.send((
                        stored.clone(),
                        Some((reply, info, store_at.as_ref().map(|s| s.1.clone()))),
                    ));
                    continue;
                }
                api::Command::ApplyUpdate { local: false, .. }
                | api::Command::CheckForUpdates { local: false }
                | api::Command::AllowNdi { local: false } => Err(error(
                    ErrorCode::Rejected,
                    "only on the computer that runs the core",
                )),
                api::Command::ApplyUpdate { local: true, request } => match updates.may_apply(&request, cue.restart_position(t)) {
                    Ok(asset) => {
                        println!("restarting into update {}", asset.Version);
                        apply_update = Some(asset); // after this frame: saves first, then Velopack
                        Ok(api::done(0))
                    }
                    Err(e) => Err(e),
                },
                api::Command::CheckForUpdates { local: true } => updates
                    .check_now()
                    .map(|()| api::done(0))
                    .map_err(|e| error(ErrorCode::Rejected, e)),
                api::Command::AllowNdi { local: true } => {
                    check_firewall(true); // Windows asks for an administrator; GetSetup shows the result
                    Ok(api::done(0))
                }
                api::Command::IdentifyDisplays { local: false }
                | api::Command::ImportProPresenter { local: false, .. }
                | api::Command::RestoreBackup { local: false, .. } => Err(error(
                    ErrorCode::Rejected,
                    "only for programs on the computer that runs the core",
                )),
                // never while anything is on air: a number would cover an output (the LED wall)
                api::Command::IdentifyDisplays { local: true } if cue.live_rundown().is_some() || cue.show.anything_on_air(t) => {
                    Err(error(
                        ErrorCode::Rejected,
                        "something is on air: Identify would cover the outputs",
                    ))
                }
                api::Command::IdentifyDisplays { local: true } => {
                    display::identify(3);
                    Ok(api::done(0))
                }
                api::Command::ImportProPresenter {
                    folder,
                    local: true,
                } => {
                    let folder = match folder.trim() {
                        "" => propresenter.as_ref().map(|p| p.0.clone()),
                        f => Some(std::path::PathBuf::from(f)),
                    };
                    match (folder, &store_link) {
                        (_, None) => Err(error(
                            ErrorCode::Rejected,
                            "this run reads a library file, not the store",
                        )),
                        (Some(f), _) if !f.join("Libraries").is_dir() => Err(error(
                            ErrorCode::NotFound,
                            format!("{} has no Libraries folder", f.display()),
                        )),
                        (None, _) => Err(error(
                            ErrorCode::NotFound,
                            "no ProPresenter folder was found on this computer",
                        )),
                        (Some(f), Some((saves, _))) => {
                            // on a helper thread (a whole library takes a while); the store thread
                            // backs up and writes it; the frame thread swaps it in between frames
                            let (local, auto) = (settings.screens.clone(), settings.auto.clone());
                            let (saves, swaps, bibles, api, previous) = (
                                saves.clone(),
                                PendingSwap::start(&mut pending_swap, false),
                                opt("--bibles"),
                                live_api.clone(),
                                docs.clone(),
                            );
                            std::thread::spawn(move || {
                                core::system::awaited_thread();
                                let (lib, report) = match import_propresenter(&f, bibles.clone()) {
                                    Ok(import) => import,
                                    Err(e) => {
                                        let _ = reply.send(Err(error(ErrorCode::Rejected, e)));
                                        return;
                                    }
                                };
                                let answer = api::Answer::ImportReport(api::pb::ImportReport {
                                    presentations: lib.presentations.len() as u32,
                                    skipped: report.skipped.len() as u32, ..Default::default() });
                                let (done, heard) = std::sync::mpsc::channel();
                                let stored = saves
                                    .send(core::persist::Save::Import(Box::new(lib.clone()), done))
                                    .ok()
                                    .and_then(|()| heard.recv().ok())
                                    .unwrap_or_else(|| Err("the store is closed".into()));
                                match stored {
                                    Ok(()) => {
                                        let _ =
                                            swaps.send(Swap::new(lib, &local, &auto, previous, reply, answer, api, bibles));
                                    }
                                    Err(e) => {
                                        let _ = reply.send(Err(error(
                                            ErrorCode::Rejected,
                                            format!("store import: {e}"),
                                        )));
                                    }
                                }
                            });
                            continue; // answered once the library is on
                        }
                    }
                }
                api::Command::RestoreBackup {
                    path,
                    test_library,
                    local: true,
                } => {
                    // only a file the backup list offers, or the testers' copy from the feed
                    let feed = core::update::test_library_feed();
                    let listed = if test_library {
                        feed.is_some()
                    } else {
                        store_at
                            .as_ref()
                            .map(|s| engine::store::backup::list(&s.1))
                            .unwrap_or_default()
                            .into_iter()
                            .any(|(p, ..)| p.display().to_string() == path)
                    };
                    match &store_link {
                        None => Err(error(
                            ErrorCode::Rejected,
                            "this run reads a library file, not the store",
                        )),
                        Some(_) if !listed => Err(error(
                            ErrorCode::NotFound,
                            if test_library {
                                "the test library is unavailable on this computer".into()
                            } else {
                                format!("{path} is not one of the backups")
                            },
                        )),
                        Some((saves, _)) => {
                            let (local, auto) = (settings.screens.clone(), settings.auto.clone());
                            let (saves, swaps, bibles, api, previous) = (
                                saves.clone(),
                                PendingSwap::start(&mut pending_swap, true),
                                opt("--bibles"),
                                live_api.clone(),
                                docs.clone(),
                            );
                            std::thread::spawn(move || {
                                core::system::awaited_thread();
                                let (done, heard) = std::sync::mpsc::channel();
                                let path = match feed.filter(|_| test_library) {
                                    Some(f) => core::update::fetch_test_library(
                                        &f,
                                        &core::settings::data_dir(),
                                    ),
                                    None => Ok(path.into()),
                                };
                                let read = path.clone().and_then(|p| {
                                    saves
                                        .send(core::persist::Save::Restore(p, done))
                                        .ok()
                                        .and_then(|()| heard.recv().ok())
                                        .unwrap_or_else(|| Err("the store is closed".into()))
                                });
                                if let (true, Ok(p)) = (test_library, &path) {
                                    let _ = std::fs::remove_file(p); // in the store now
                                }
                                match read {
                                    Ok(lib) => {
                                        let answer =
                                            api::Answer::ImportReport(api::pb::ImportReport {
                                                presentations: lib.presentations.len() as u32,
                                                skipped: 0, ..Default::default() });
                                        let _ =
                                            swaps.send(Swap::new(*lib, &local, &auto, previous, reply, answer, api, bibles));
                                    }
                                    Err(e) => {
                                        let _ = reply.send(Err(error(
                                            ErrorCode::Rejected,
                                            format!("restore: {e}"),
                                        )));
                                    }
                                }
                            });
                            continue; // answered once the library is on
                        }
                    }
                }
                api::Command::GetLooks => Ok(api::Answer::Looks(look_list(&cue, &lib.screens, &lib.backgrounds))),
                edit => match edits::Change::prepare(edit, live_api.as_ref(), &docs, &cue, &lib) {
                    Err(e) => Err(e),
                    Ok((change, done)) => {
                        pending_edit = Some(change.submit(store_link.as_ref().map(|(tx, _)| tx), done, reply));
                        continue;
                    }
                },
            };
            if let (Some(log), Some(action)) = (&mut flight, live) {
                log.live(n, &cue.show, action, result.is_ok());
            }
            let _ = reply.send(result);
        }
        let commands_ms = commands_from.elapsed().as_secs_f64() * 1e3;
        if !held_back.is_empty() {
            let on_air = |id: &str| !cue.show.cleared && cue.show.presentation.id == id;
            let (go, stay): (Vec<_>, Vec<_>) = held_back
                .drain(..)
                .partition(|(c, _)| matches!(c, api::Command::Prepared(p) if !on_air(&p.id)));
            held_back = stay;
            for item in go {
                let _ = own_queue.send(item); // applied next frame, revision-checked as ever
            }
        }
        if let Some(what) = editor_change.take() {
            // the outputs it changes are drawn again next frame (dirty tracking), the rest keep theirs
            let before = late_ms.recent_max(rate.fps().round() as usize);
            println!(
                "editor apply: {what} at {t:.2} s, requests {commands_ms:.1} ms, {:.1} ms before the next frame",
                clock.time_left().as_secs_f64() * 1e3
            );
            screens_changed_at = Some((t, clock.skipped, before));
        }
        changed |= cache.refresh_checked(&cue.show, t, &mut r);
        // cue completion: in this frame loop, so an automatic advance keeps to the frame clock
        publish(cache.tick_cue(&mut cue, &mut r, t), &mut changed);
        let on_air = cue.show.anything_on_air(t);
        core::system::set_on_air(on_air);
        #[cfg(target_os = "macos")]
        if on_air {
            presentation.get_or_insert_with(display::Presentation::begin);
        } else {
            presentation = None;
        }
        if cue.show.standby_on() != standby_mark {
            standby_mark = cue.show.standby_on();
            let saved = if standby_mark { std::fs::write(&standby_path, b"") } else { std::fs::remove_file(&standby_path) };
            if let Err(e) = saved { eprintln!("standby not kept for a restart: {e}"); }
        }
        if sync_dir.is_some() && let Some((tx, _)) = &store_link {
            let live = cue.show.anything_on_air(t).then(|| cue.confirmed_rundown().unwrap_or_default());
            if live != air_mark.as_deref() {
                air_mark = live.map(str::to_owned);
                let _ = tx.send(core::persist::Save::Air(air_mark.clone()));
            }
        }
        if cue.show.anything_on_air(t)
            && let Some(task) = &visual_check
        {
            task.yield_to_show();
        }
        probe.set_live(cue.live_rundown().is_some() || cue.show.anything_on_air(t));
        if changed {
            cue.refresh_stage_next(t);
            r.clear_preload_pins();
            cache.start_warm(&cue.show, targets.iter().map(|t| &t.screen)); // the look-ahead moves on
            need_preload = true; // in this frame's slack, below: the live slide comes first
        }
        // The same Next command now points at a new share. Leave Program on its last picture.
        let share = core::laptop::input().share();
        if changed || look_ahead || share != laptop_share {
            laptop_share = share;
            previews.look_ahead(&cue, t);
            look_ahead = false;
        }
        r.update(t);
        // audio after the videos advance (a cue's sound starts at its video's epoch, set by the
        // first frame_at), before the screens render: the device still gets its block a frame
        // ahead, NDI sends it after each screen's video below
        let mut wants = cache.sounding(&cue.show);
        if let Some(track) = cue.show.soundtrack(&sound) { wants.push(track); }
        let upcoming = cache.upcoming_sound(&cue, &r, t);
        sound.sync_music(&wants, &r, t, cue.show.pause_segment_music(), upcoming);
        let len = sound.mixer.render(n);
        while let Ok((generation, out)) = opened_rx.try_recv() {
            // a device opened for older settings is dropped; dropping joins its thread, so off this one
            let out = if generation == device_generation {
                opened_generation = Some(generation);
                if let Some(d) = &out {
                    println!(
                        "audio device: {} at {:+.1} dB",
                        d.stats.status.lock().expect("status"),
                        settings.audio.gain_db
                    );
                }
                std::mem::replace(&mut device_out, out)
            } else {
                out
            };
            if let Some(old) = out {
                std::thread::spawn(move || core::system::awaited_work(|| drop(old)));
            }
        }
        if let Some(dev) = device_out.as_mut() {
            dev.push_at(
                sound.mixer.block(device_mix).0,
                len,
                device_gain,
                sound.mixer.block_start(),
            );
        }
        // the meter reads what leaves for the device (after its gain), else the first NDI screen's sound
        let meter = match (&device_out, targets.iter().find_map(|t| t.audio)) {
            (Some(_), _) => Some((device_mix, device_gain)),
            (None, ndi) => ndi.map(|out| (out, 1.0)),
        }
        .map_or((-120.0, -120.0, false), |(out, gain)| {
            let (block, len) = sound.mixer.block(out);
            core::sound::peaks(block, len, gain)
        });
        render_all(
            &cue.show,
            &mut targets,
            t,
            rate.fps(),
            &mut cache,
            &mut r,
            every_frame,
            previews.list.iter().any(|p| p.scene.is_some()),
            !monitors_only || previews.list.iter().any(|p| !p.scene.as_ref().is_some_and(|s| s.drawn_there)),
        );
        let late_media = std::mem::take(&mut cache.waiting);
        checkpoint_due |= cue.show.waiting_for_picture() && !late_media;
        cue.show.drawn(late_media, t);
        // Screens that browsers draw themselves: what changed goes out, and no picture.
        for p in &mut previews.list {
            let Some(stream) = &mut p.scene else { continue };
            let screen = &targets[p.screen].screen;
            let (ahead, size) = (!p.next.is_empty(), (screen.width, screen.height));
            if ahead && (changed || t - p.scene_at < 0.1) { continue; }
            p.scene_at = t;
            let next = ahead.then(|| show::frame_ahead(p.show.as_ref(), &cue.show, screen, t, rate.fps(), &mut cache, &mut r));
            let source = |id: &str| targets.iter().find(|s| s.screen.id == id).and_then(|s| Some((s.frame.as_ref()?, (s.screen.width, s.screen.height), s.opacity)));
            let opacity = if ahead { 1.0 } else { targets[p.screen].opacity };
            let moment = next.as_ref().or(targets[p.screen].frame.as_ref()).and_then(|f| scenes.state(f, size, t, opacity, &source, &|id| cache.known(id), &mut r));
            if !stream.drawn_there && moment.is_some() {
                // Live and Next must both send a fresh picture when the browser stops drawing.
                p.shm.scene_started();
                p.stale = true;
                p.drawn = None;
            }
            stream.show(moment);
        }
        // Previews due this frame: screens scaled down from what they just rendered, a Next drawn
        // offscreen at its own size. Read back below, in the NDI batch's wait.
        let mut batch = core::preview::Readbacks::default();
        let mut monitor_draws = Vec::new();
        let mut preview_outs = Vec::new();
        let mut monitors = Vec::new();
        for p in &mut previews.list {
            // a new Next lays out its slide: not in the frame that already puts a new one on air
            if p.next.is_empty() && targets[p.screen].dirty {
                p.stale = true;
            }
            #[cfg(windows)]
            p.finish_shared(&r);
            if p.scene.as_ref().is_some_and(|s| s.drawn_there) { continue; }
            if (changed && !p.next.is_empty()) || !p.due(t, rate.fps()) {
                continue;
            }
            // a preview that did not change is written twice a second: the operator app redraws a
            // preview only when a new one arrives
            let heartbeat = every_frame || t - p.written >= 0.5;
            if p.next.is_empty() {
                #[cfg(windows)]
                if let Some(frame) = p.shared_frame(&mut r, &targets[p.screen].out) {
                    if let renderer::SharedFrame::Draw(commands) = frame {
                        monitor_draws.extend(commands);
                        (p.stale, p.written) = (false, t);
                        preview_frames += 1;
                    }
                    continue;
                }
                if !p.stale && !every_frame {
                    if heartbeat && p.shm.repeat() {
                        p.written = t;
                        preview_frames += 1;
                    }
                    continue;
                }
            } else {
                let f = show::frame_ahead(
                    p.show.as_ref(),
                    &cue.show,
                    &p.small,
                    t,
                    rate.fps(),
                    &mut cache,
                    &mut r,
                );
                let drawn = f.drawn(&r);
                if drawn.is_some() && drawn == p.drawn && !every_frame {
                    if heartbeat && p.shm.repeat() {
                        p.written = t;
                        preview_frames += 1;
                    }
                    continue;
                }
                p.drawn = drawn;
                r.render(&mut p.out, &f.scene());
            }
            let (index, draw) = batch.assign(p.screen, p.out.width, p.out.height, !p.next.is_empty());
            if draw && p.next.is_empty() {
                monitor_draws.push(r.compose_downscale(&p.out, &targets[p.screen].out));
            }
            let (picture, write) = p.readback(t);
            if draw { preview_outs.push(picture); }
            monitors.push((index, write));
        }
        r.submit_outputs(monitor_draws);
        let sample_due = n >= next_output_sample;
        if sample_due {
            // Keep sampling even if a late render skipped the intended tick.
            next_output_sample = n + (rate.fps() / 2.0).round() as u64;
            outputs = ndi_outputs(&mut targets, &ndi_out);
            health_outputs
                .lock()
                .expect("health outputs")
                .clone_from(&outputs);
            let used = cue.looks_in_use();
            if used != health_looks {
                health_looks = used;
                let _ = health.send(core::studio::Msg::Own(own_now(rate, &cue, &lib, library_start)));
            }
        }
        // The frame has been composed. The store writer runs off the frame thread.
        if changed || checkpoint_due {
            checkpoint_due = false;
            let confirmed_ms = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)
                .unwrap_or_default().as_millis() as i64;
            let updates = cue.save_progress(&mut docs, &mut last_service, confirmed_ms);
            if !updates.is_empty() {
                cue.set_docs(docs.clone());
                if let Some((api, _)) = &api {
                    api.library(&docs, None);
                }
                if let Some(restore) = pending_swap.as_mut().filter(|p| p.restore) {
                    // Do not write an old rundown over the restored version.
                    restore.deferred_progress.extend(updates);
                } else if let Some(edit) = &mut pending_edit {
                    edit.progress.extend(updates);
                } else if let Some((saves, _)) = &store_link {
                    for id in updates {
                        let _ = saves.send(core::persist::rundown(&docs, &id));
                    }
                }
            }
        }
        // The speaker's page says whether the hall sees the laptop (laptop.rs).
        core::laptop::input().set_on_air(!cue.show.standby_on() && cue.show.on_air().is_some_and(core::laptop::on_card));
        if let Some((api, _)) = &api {
            let wall = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_or(0, |d| d.as_millis() as i64);
            let playing = sound.playing();
            let track = playing.iter().find(|(k, ..)| k.starts_with("track:"));
            let carried = settings.device_config().is_some() || targets.iter().any(|t| t.audio.is_some());
            let unheard = !carried && !playing.is_empty();
            sound_lost = !carried && (sound_lost || unheard);
            let audio_state = api::pb::AudioState {
                track_elapsed: track.map_or(0.0, |t| t.1),
                track_duration: track.and_then(|t| t.2).unwrap_or(0.0),
                video_sounds: playing.iter().filter_map(|(k, ..)| show::video_path(k)).map(str::to_owned).collect(),
                peak_left: meter.0,
                peak_right: meter.1,
                clip: meter.2,
                device: settings.audio.output.clone(),
                device_ok: device_out
                    .as_ref()
                    .is_some_and(|d| d.stats.playing.load(std::sync::atomic::Ordering::Relaxed)),
                device_status: device_out.as_ref().map_or_else(
                    || {
                        if settings.device_config().is_some() {
                            "opening".into()
                        } else {
                            String::new()
                        }
                    },
                    |d| d.stats.status.lock().expect("status").clone(),
                ),
                unheard,
            };
            let mut telemetry =
                core::control::telemetry(cue.telemetry(t), n, t, wall, &outputs, audio_state);
            if let Some(look) = cue.show.look.as_deref() {
                telemetry.text_backdrop = backdrop_pb(look.text_backdrop) as i32;
            }
            telemetry.entrance = api::pb::Entrance::from(cue.show.active_entrance()) as i32;
            cache.media_telemetry(&cue.show, &r, &mut telemetry);
            if let Some(s) = telemetry.segment.as_mut() { sound.segment_status(s); }
            updates.telemetry(&mut telemetry);
            telemetry.hidden_outputs = cue.show.hidden_outputs();
            telemetry.standby = cue.show.standby_on();
            telemetry.background_hidden = cue.show.background_hidden();
            telemetry.standby_logo = cue.show.standby_picture.is_some();
            telemetry.canva_sync = canva_sync.status.clone();
            telemetry.music_downloads = core::music::downloads();
            if let Some(access) = &booth_access {
                access.set_live_rundown(cue.live_rundown());
                access.service_clock(&telemetry);
                access.set_speaker_video(&cue.show, &telemetry);
            }
            api.telemetry(telemetry);
        }
        // Display screens: present now, never waiting for a vblank (Mailbox) or at most one (Fifo).
        core::hold::poll(&r);
        let settled = !late_media && cue.show.transition_progress(t) >= 1.0;
        for target in &mut targets {
            let Some(win) = &mut target.win else { continue };
            let reopened = win.reopen(&r);
            let (Some(Some(w)), Some(d)) = (win.windows.windows.first(), win.display.as_mut())
            else {
                continue;
            };
            let resized = w.take_changed() || reopened;
            let behind = target.screen.key.map_or([0; 3], engine::model::KeyColor::rgb);
            let mut presented = false;
            if resized {
                if let Some((width, height)) = w.size() {
                    r.resize_display(d, width, height);
                }
            }
            // a new swapchain (resized, monitor back) needs the picture even if it did not change
            if w.size().is_some() && (target.dirty || resized) {
                if r.present(d, &target.out, behind) {
                    presented = true;
                    #[cfg(target_os = "macos")]
                    if resized { w.reveal(); }
                } else {
                    // Retry static cues too, even when the GPU has no new picture to draw.
                    w.retry();
                }
            }
            if let Some(held) = &mut win.held {
                let still = target.drawn.is_some() || target.opacity == 0.0;
                held.frame(&r, &target.out, w, t, core::hold::Frame { presented, still, settled, taken: changed || resized, behind });
            }
        }
        for target in &mut targets {
            if let Some(sdi) = &mut target.sdi { sdi.frame(&r, &target.out, target.dirty); }
        }
        // NDI screens that changed: one GPU conversion pass and one wait for all of them (and the
        // previews due), then send. A screen that did not change sends its last frame again.
        let mut ndi_outs: Vec<(&mut renderer::Output, bool, bool)> = Vec::new();
        let mut frames = Vec::new();
        for target in targets
            .iter_mut()
            .filter(|t| t.screen.output.starts_with("ndi:") && (t.dirty || t.last_ndi.is_none()))
        {
            ndi_outs.push((
                &mut target.out,
                target.screen.premultiplied_alpha,
                target.screen.alpha,
            ));
            // Reclaim the buffer only after the NDI worker has released its
            // reference. A slow sender keeps its own frame without blocking us.
            frames.push(target.last_ndi.take().and_then(std::sync::Arc::into_inner).unwrap_or_default());
        }
        let rb = Instant::now();
        let readback = !ndi_outs.is_empty() || !preview_outs.is_empty();
        r.read_ndi_into(&mut ndi_outs, &mut frames, &preview_outs, |i, rows| {
            for (index, write) in &mut monitors {
                if *index == i && write(rows) {
                    preview_frames += 1;
                }
            }
        });
        drop(monitors); // Release the previews before a screen change can remap them.
        let copy_ms = rb.elapsed().as_secs_f64() * 1e3;
        readback_ms.push(copy_ms);
        let out = clock.lateness(n).as_secs_f64() * 1e3;
        out_ms.push(out);
        out_window.push(out);
        let sent = Instant::now();
        let timecode = (clock.due(n).as_nanos() / 100) as i64;
        for target in targets.iter_mut().filter(|t| t.omt.is_some()) {
            target.omt_stale |= target.dirty;
            if target.omt_stale && let Some(frame) = r.network_texture(&target.out, &mut target.omt_pool) {
                target.last_omt = Some(frame);
                target.omt_stale = false;
            }
            if let (Some(output), Some(frame)) = (&target.omt, &target.last_omt) {
                let audio = target.audio.map(|out| {
                    let (block, len) = sound.mixer.block(out);
                    core::ndi_out::Audio { planar: block.to_vec(), samples: len, timecode: sound.mixer.block_timecode() }
                });
                output.send(frame.clone(), rate.ndi(), timecode, audio);
                target.video_window.submitted(missed_deadlines);
            }
        }
        let mut frames = frames.into_iter(); // the changed screens', in screen order
        let mut batch = Vec::new();
        for t in targets
            .iter_mut()
            .filter(|t| t.screen.output.starts_with("ndi:"))
        {
            // A change after an intentional hold has no missed deadlines
            // until the next consecutive frame of motion.
            let receivers = t.ndi.map_or(0, |i| ndi_out.state(i).0.receivers).max(every_frame as u32);
            let steady = still_every_frame || t.audio.is_some();
            let continuous = receivers > 0 && (steady || (t.dirty && t.cadence.moving()));
            let changed = t.dirty || t.last_ndi.is_none();
            if changed {
                // or nothing sent yet (the screen drawn before the clock started)
                // Leave a failed copy due next frame. Its sound still goes out now.
                t.last_ndi = frames.next().filter(|f| !f.is_empty()).map(std::sync::Arc::new);
            }
            // the picture after a test image is a new one to the receiver
            let shift = t.cadence.next(changed || t.testing, steady, receivers, rate.fps().round() as u64);
            let video = t.last_ndi.clone().filter(|_| shift.is_some());
            let Some(i) = t.ndi else { continue };
            let s = &t.screen;
            let pattern = probe.pattern(s, || {
                let tally = ndi_out.state(i).0;
                tally.receivers == 1 && tally.preview && !tally.program && t.last_ndi.is_some()
            });
            // Never cache the test image. Restore the actual frame on the
            // very next tick, including after cancellation or a new take.
            let was_testing = std::mem::replace(&mut t.testing, pattern.is_some());
            let video = pattern.or(video).or_else(|| if was_testing { t.last_ndi.clone() } else { None });
            let video = video.map(|data| core::ndi_out::Video {
                // an opaque frame of an alpha screen comes back as UYVY (Renderer::ndi_opaque_uyvy)
                alpha: s.alpha && data.len() > (s.width * s.height * 2) as usize,
                data,
                width: s.width,
                height: s.height,
                timecode: timecode + shift.unwrap_or(0),
                rate: rate.ndi(),
            });
            // its timecode is its first sample's clock time, as the video's is the frame's; sound
            // goes out every frame, still picture or not
            let audio = t.audio.map(|out| {
                let (block, len) = sound.mixer.block(out);
                core::ndi_out::Audio {
                    planar: block.to_vec(),
                    samples: len,
                    timecode: sound.mixer.block_timecode(),
                }
            });
            if video.is_some() {
                t.video_window.submitted(if continuous { missed_deadlines } else { 0 });
            }
            batch.push((i, video, audio));
        }
        // Compression is off the render thread. Only the diagnostic mode waits for it here.
        if !batch.is_empty() {
            ndi_out.send(batch, every_frame);
        }
        let submit_ms = sent.elapsed().as_secs_f64() * 1e3;
        send_ms.push(submit_ms);
        if !readback {
            r.wait(); // there was no readback wait, but a physical output may have drawn
        }
        let ms = w.elapsed().as_secs_f64() * 1e3;
        if ms > slowest[2].0 {
            slowest[2] = (ms, w.duration_since(started).as_secs_f64());
            slowest.sort_unstable_by(|a, b| b.0.total_cmp(&a.0));
        }
        work.push(ms);
        frame_window.push(rate.fps(), ms, if readback { copy_ms } else { 0. }, missed_deadlines);
        if sample_due {
            let enabled = !matches!(settings.audio.output.trim(), "" | "none");
            let playing = opened_generation == Some(device_generation) &&
                device_out.as_ref().is_some_and(|d| d.stats.playing.load(std::sync::atomic::Ordering::Relaxed));
            let mut b = frame_window.sample(enabled, playing);
            if sound_lost { b.set_audio(api::pb::AudioSink::Unheard); }
            b.adapter = r.adapter_name().to_owned();
            b.software_renderer = r.software_renderer();
            b.vulkan_video = r.hardware_video();
            b.texture_cache_mib = ((cache.image_bytes() as u64 + r.layer_cache_bytes()) >> 20) as u32;
            let windows = cfg!(any(windows, target_os = "macos")) && open_windows;
            b.displays = targets.iter().filter_map(|t| display_link(t, windows)).collect();
            cache.video_health(&cue.show, &r, &mut b);
            if let Some(log) = &mut flight {
                let us = |ms: f64| (ms * 1000.).round() as u32;
                // The stall may fall between samples. Retain a one-second peak.
                let frames = rate.fps().ceil() as usize;
                log.sample(n, &cue.show, core::flight::Sample {
                    rate: rate.ratio(),
                    peak_work_us: us(work.recent_max(frames)),
                    p99_us: b.work_p99_us,
                    peak_copy_us: us(readback_ms.recent_max(frames)),
                    peak_send_us: us(send_ms.recent_max(frames)),
                    skipped: clock.skipped,
                    gpu_cache_mib: b.texture_cache_mib,
                    decoder_failures: b.failed_videos,
                    audio_sink: b.audio,
                    outputs: outputs.iter().map(Into::into).collect(),
                });
            }
            probe.publish(b);
        }
        frames_done += 1;
        window.push(ms);
        // Between frames, after this one went out: a new frame rate, a new library, new outputs.
        // Outputs that do not change keep their render target, sender and window untouched.
        if let Some(new) = pending_rate.take().filter(|&x| x != rate) {
            rate = new;
            let (num, den) = rate.ratio();
            clock.retime(num, den);
            sound.mixer.set_rate((num, den), clock.next_frame());
            sound.set_fps(rate.fps());
            if let Some(access) = &booth_access { access.set_frame_rate(rate); }
            println!("rate: {rate} fps from frame {}", clock.next_frame());
            // Retiming alone must not rebase the on-air cue, invalidate its artwork or
            // restart previews. A simultaneous change to an output still takes the full path.
            if let Some(screens) = pending_screens.take_if(|screens| {
                !(reviewing && targets.is_empty()) && screens.len() == lib.screens.len()
                    && screens.iter().zip(&lib.screens).all(|(a, b)| same_output(a, b))
            }) {
                let before = late_ms.recent_max(rate.fps().round() as usize);
                screens_changed_at = Some((t, clock.skipped, before));
                for target in &mut targets {
                    target.screen.fps = rate.fps();
                    fit_sdi(target);
                }
                std::sync::Arc::make_mut(&mut lib).screens = screens;
                let _ = health.send(core::studio::Msg::Own(own_now(rate, &cue, &lib, library_start)));
            }
        }
        let incoming = pending_swap.as_ref().filter(|_| pending_edit.is_none())
            .map(|pending| pending.receiver.try_recv());
        if let Some(Err(std::sync::mpsc::TryRecvError::Disconnected)) = incoming
            && let Some(pending) = pending_swap.take()
            && let Some((saves, _)) = &store_link
        {
            // Failed restore: the current service still owns its progress.
            for id in pending.deferred_progress {
                let _ = saves.send(core::persist::rundown(&docs, &id));
            }
        }
        if let Some(Ok(swap)) = incoming {
            let pending = pending_swap.take().expect("pending library");
            let began = Instant::now();
            let Swap {
                mut stage,
                docs: mut new_docs,
                learned: new_learned,
                presentations,
                reply,
                answer,
            } = swap;
            library_screens = std::mem::take(&mut stage.screens);
            stage.screens = screens_for(&settings, &library_screens, rate);
            if !pending.restore {
                new_docs.retain_plans_from(&docs);
            }
            docs = new_docs;
            if let Some(access) = &booth_access { access.update_originals(&docs); }
            *learned.borrow_mut() = new_learned;
            let next = std::sync::Arc::new(stage);
            cue.rebase(next.clone(), docs.clone());
            cue.show.auto = std::sync::Arc::new(learned.borrow().clone().with(
                &settings.auto,
                cue.show.look_names(),
                cue.show.stage_names(),
            ));
            lib = next;
            if let Some((api, _)) = &api {
                api.reload(&docs);
            }
            if let Some(p) = &prep {
                for job in core::prep::playlist_jobs(&docs) {
                    let _ = p.send(job);
                }
            }
            cache.forget_slides(); // the old library's
            pending_screens = Some(lib.screens.clone());
            println!(
                "library: {presentations} presentations, on in {:.1} ms; what is on air stays until it leaves",
                began.elapsed().as_secs_f64() * 1e3
            );
            let _ = reply.send(Ok(answer));
        }
        if !(reviewing && stored.first_run) && let Some(screens) = pending_screens.take() {
            if let Some(task) = &visual_check {
                task.yield_to_show();
            }
            let began = Instant::now();
            let skipped = clock.skipped;
            let mut current = Library {
                screens: screens.clone(),
                ..stage_now(&cue, &lib)
            };
            if core::presets::default_stage(&current) {
                if core::presets::complete(&mut current, &screens)
                    && let Some((saves, _)) = &store_link
                {
                    for look in &current.looks {
                        if lib.looks.iter().find(|l| l.id == look.id) != Some(look) {
                            let _ = saves.send(core::persist::Save::Look(look.clone()));
                        }
                    }
                }
                *learned.borrow_mut() = show::AutoRules::learn(&current);
            }
            let next = std::sync::Arc::new(current);
            docs.screens = std::sync::Arc::new(
                screens
                    .iter()
                    .map(|s| api::pb::ScreenInfo {
                        id: s.id.clone(),
                        name: s.name.clone(),
                        stage: s.stage,
                        alpha: s.alpha,
                        width: s.width,
                        height: s.height,
                    })
                    .collect(),
            );
            cue.update_display(next.clone(), docs.clone());
            if core::presets::default_stage(&next) {
                cue.show.auto = std::sync::Arc::new(learned.borrow().clone().with(
                    &settings.auto,
                    cue.show.look_names(),
                    cue.show.stage_names(),
                ));
            }
            lib = next;
            cache.forget_slides();
            let (now, what) = apply_screens(
                std::mem::take(&mut targets),
                &screens,
                &mut r,
                open_windows,
                &ndi_out,
            );
            targets = now;
            route_sound(
                &mut targets,
                &mut sound,
                &mut ndi_mix,
                device_mix,
                settings.audio.ndi,
            );
            previews.remap(&targets.iter().map(|t| &t.screen).collect::<Vec<_>>());
            if let Some((api, _)) = &api {
                api.reload(&docs);
            }
            look_ahead = true; // converted slides are kept per screen size: nothing to forget
            r.clear_preload_pins();
            cache.start_warm(&cue.show, targets.iter().map(|t| &t.screen));
            need_preload = true;
            outputs = ndi_outputs(&mut targets, &ndi_out);
            health_outputs.lock().expect("health outputs").clone_from(&outputs);
            let _ = health.send(core::studio::Msg::Own(own_now(rate, &cue, &lib, library_start)));
            println!(
                "screens set up again in {:.1} ms, {:.1} ms before the next frame (frame work {ms:.1} ms, requests {commands_ms:.1} ms): {}",
                began.elapsed().as_secs_f64() * 1e3,
                clock.time_left().as_secs_f64() * 1e3,
                if what.is_empty() {
                    "no output changed".to_owned()
                } else {
                    what.join(", ")
                }
            );
            let before = late_ms.recent_max(rate.fps().round() as usize);
            screens_changed_at = Some((t, skipped, before));
        }
        for (reply, local) in waiting.drain(..) {
            // written now that it is applied, and answered once written
            let info = setup_now!(local);
            let _ = save.send((
                stored.clone(),
                Some((reply, info, store_at.as_ref().map(|s| s.1.clone()))),
            ));
        }
        // what the outputs that did not change did around a change: frames skipped and the latest
        // start in the second after it (the real-core test reads this line)
        if let Some((at, skipped, before)) = screens_changed_at.filter(|c| t - c.0 >= 1.0) {
            let worst = late_ms.recent_max(rate.fps().round() as usize);
            println!(
                "after the change at {at:.2} s: {} frames skipped, latest frame start {worst:.2} ms ({before:.2} ms in the second before)",
                clock.skipped - skipped
            );
            screens_changed_at = None;
        }
        // Slack until the next deadline (less a 4 ms margin) goes to the next slide and to warming.
        let margin = std::time::Duration::from_millis(4);
        r.trim_layer_cache();
        cache.poll_media(&mut r, clock.time_left().saturating_sub(margin));
        cache.poll_videos(&mut r);
        need_preload |= cache.retire_idle_videos(&cue.show, t, &mut r);
        if need_preload && clock.time_left() > margin * 2 {
            need_preload = !cache.preload(
                &cue.show,
                targets.iter().map(|t| (&t.screen, &t.out)),
                t,
                rate.fps(),
                &mut r,
                clock.time_left().saturating_sub(margin).min(margin),
            );
            if !need_preload && clock.time_left() > margin * 2 {
                cache.preload_edit(&cue, rate.fps(), &mut r);
            }
        }
        let screens: Vec<&engine::model::Screen> = targets.iter().map(|t| &t.screen).collect();
        cache.warm_some(
            &cue.show,
            &screens,
            &mut r,
            clock.time_left().saturating_sub(margin),
        );
        if t >= next_report {
            let (images, videos) = cache.loaded();
            println!(
                "[{:>6.0} s] {} frames, skipped {}, work p95 {:.2} ms p99 {:.2} ms max {:.2} ms, memory {} MB, GPU images {images} ({} MB) videos {videos}, presentations {visited}",
                t,
                window.len(),
                clock.skipped - skipped_before,
                window.percentile(0.95),
                window.percentile(0.99),
                window.percentile(1.0),
                core::mem::resident_mb().map_or("?".into(), |m| m.to_string()),
                cache.image_bytes() >> 20
            );
            if !outputs.is_empty() {
                println!("{:>10} NDI {}", "", describe_outputs(&outputs, &targets));
            }
            #[cfg(windows)]
            if let Some((private_mb, handles)) = core::mem::private_mb_and_handles() {
                println!("{:>10} private {private_mb} MiB, handles {handles}", "");
            }
            println!(
                "{:>10} NDI out after due: p99 {:.1} ms max {:.1} ms",
                "",
                out_window.percentile(0.99),
                out_window.percentile(1.0)
            );
            out_window.clear();
            window.clear();
            skipped_before = clock.skipped;
            next_report += report_every;
        }
        if let (Some(dir), Some(&at)) = (&snapshots, snapshot_at.first()) {
            if t >= at {
                snapshot_at.remove(0);
                std::fs::create_dir_all(dir).ok();
                for target in &targets {
                    let mode = if target.screen.alpha {
                        AlphaMode::Straight
                    } else {
                        AlphaMode::Opaque
                    };
                    let Ok(px) = r.try_read_rgba(&target.out, mode) else {
                        eprintln!("Snapshot unavailable for {}", target.screen.name);
                        continue;
                    };
                    let name = format!("{:05.2}s {}.png", t, target.screen.name);
                    image::save_buffer(
                        dir.join(name),
                        &px,
                        target.screen.width,
                        target.screen.height,
                        image::ExtendedColorType::Rgba8,
                    )
                    .ok();
                }
            }
        }
    }
    drop(watch);
    let wall = started.elapsed().as_secs_f64();
    if let Some(task) = visual_check {
        task.stop();
    }
    // Release pending save_deck replies before waiting for the import worker.
    drop(commands);
    core::cameras::close();
    if !decks.shutdown() {
        eprintln!("presentation import did not confirm shutdown");
    }
    // The preview device must finish closing before the Live device does.
    // Concurrent EGL and Vulkan teardown can deadlock the graphics driver.
    drop(draft_output);
    let _ = draft_worker.join();
    targets.iter_mut().filter_map(|t| t.sdi.take()).for_each(core::sdi::SdiOut::close);
    core::hold::end();
    if frames_done > TimingHistory::CAPACITY {
        println!("frame timing percentiles cover the last {} frames", TimingHistory::CAPACITY);
    }
    let cpu_s = cpu.elapsed().as_secs_f64();
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get()) as f64;
    let slowest: Vec<String> = slowest
        .iter()
        .take(frames_done)
        .map(|(ms, t)| format!("{ms:.1} ms at {t:.2} s"))
        .collect();
    println!(
        "frames: {} in {:.1} s, skipped {}; start lateness p99 {:.2} ms",
        frames_done,
        wall,
        clock.skipped,
        late_ms.percentile(0.99)
    );
    println!(
        "frame work for {} screens: median {:.2} ms, p95 {:.2} ms, p99 {:.2} ms, max {:.2} ms (budget {:.2} ms)",
        targets.len(),
        work.percentile(0.5),
        work.percentile(0.95),
        work.percentile(0.99),
        work.percentile(1.0),
        1000.0 / rate.fps()
    );
    println!(
        "NDI readback: p99 {:.2} ms max {:.2} ms; send p99 {:.2} ms max {:.2} ms; NDI out after due: median {:.2} ms, p99 {:.2} ms, max {:.2} ms",
        readback_ms.percentile(0.99),
        readback_ms.percentile(1.0),
        send_ms.percentile(0.99),
        send_ms.percentile(1.0),
        out_ms.percentile(0.5),
        out_ms.percentile(0.99),
        out_ms.percentile(1.0)
    );
    if !clock.skips.is_empty() {
        let at: Vec<String> = clock
            .skips
            .iter()
            .map(|(t, n)| format!("{n} at {t:.2} s"))
            .collect();
        println!("skips: {}", at.join(", "));
    }
    println!("slowest frames (entire run): {}", slowest.join(", "));
    let dropped: u64 = targets
        .iter()
        .filter_map(|t| t.ndi)
        .map(|i| ndi_out.state(i).1)
        .sum();
    if targets.iter().any(|t| t.ndi.is_some()) {
        println!("NDI frames a newer one replaced (the NDI thread fell behind): {dropped}");
    }
    if preview_frames > 0 {
        println!(
            "preview frames written: {:.1} per second",
            preview_frames as f64 / wall
        );
    }
    println!(
        "screens drawn: {}",
        targets
            .iter()
            .map(|t| format!(
                "{} {:.1}%",
                t.screen.name,
                100.0 * t.drawn_frames as f64 / frames_done.max(1) as f64
            ))
            .collect::<Vec<_>>()
            .join(", ")
    );
    println!(
        "cpu: {:.1}% of one core ({:.2}% of all {threads} threads)",
        100.0 * cpu_s / wall,
        100.0 * cpu_s / wall / threads
    );
    for t in &targets {
        if let Some(d) = t.win.as_ref().and_then(|w| w.display.as_ref()) {
            println!("display {}: {} frames not shown", t.screen.name, d.skipped);
        }
    }
    if !outputs.is_empty() {
        println!(
            "NDI outputs: {}",
            describe_outputs(&ndi_outputs(&mut targets, &ndi_out), &targets)
        );
    }
    for info in cache.video_info() {
        println!("video {info}");
    }
    for s in sound.mixer.status() {
        println!(
            "sound {}: {:.1} s played, {} late samples",
            s.info, s.media_time, s.late
        );
    }
    if let Some(dev) = &device_out {
        println!("audio device: {}", dev.stats.summary());
    }
    if let Some((saves, store)) = store_link {
        // A clean shutdown deliberately ends recovery offers. Leave done
        // marks, skipped cards and the service counter intact.
        for id in docs.clear_other_checkpoints(None) {
            let _ = saves.send(core::persist::rundown(&docs, &id));
        }
        drop(saves); // the store thread writes what is queued, then ends
        let _ = store.join();
    }
    if let Some(access) = &booth_access {
        access.shutdown();
    }
    #[cfg(target_os = "macos")]
    if desktop.is_some() && core::settings::data_dir().join("sync/install").exists() {
        // A verified transfer is committed by the next exclusive owner.
        updates.restart_current();
        return;
    }
    if let Some(asset) = apply_update {
        // a backup in this version's format, in case the new one has to be rolled back
        if let Some((path, backups, keep)) = &store_at {
            match engine::store::SqliteStore::open(path)
                .map_err(|e| e.to_string())
                .and_then(|s| {
                    engine::store::backup::rotate(&s, backups, *keep, unix_now())
                        .map_err(|e| e.to_string())
                }) {
                Ok(b) => println!("before the update: store backed up to {}", b.display()),
                Err(e) => {
                    updates.restart_current();
                    fail(&format!("backup before the update failed: {e}"));
                }
            }
        }
        let why = updates.apply(&asset); // exits when Velopack's updater starts
        updates.restart_current();
        fail(&format!("update {} not applied: {why}", asset.Version)); // the supervisor starts this version again
    }
}

/// Renders every screen for clock time `t`, then draws the live screen previews of stage layouts
/// (after all screens, so they show this frame).
fn render_all(
    show: &Show,
    targets: &mut [Target],
    t: f64,
    fps: f64,
    cache: &mut Cache,
    r: &mut Renderer,
    every_frame: bool,
    keep: bool,
    draw: bool,
) {
    let mut previews = Vec::new();
    let mut mirrors = Vec::new();
    let mut draws = Vec::new();
    let mut fades = Vec::new();
    r.begin_cache_frame();
    for (i, target) in targets.iter_mut().enumerate() {
        let opacity = show.output_opacity(&target.screen.id, t);
        let opacity_changed = target.opacity != opacity;
        target.opacity = opacity;
        if opacity == 0.0 {
            target.dirty = opacity_changed;
            target.drawn = None;
            if target.dirty { r.fade_output(&target.out, 0.0); }
            target.frame = keep.then(show::Frame::blank);
            continue;
        }
        let frame = show::frame(show, &target.screen, t, fps, cache, r);
        if !draw {
            (target.dirty, target.drawn, target.frame) = (false, None, keep.then_some(frame));
            continue;
        }
        r.protect_scene(&target.out, &frame.scene());
        let drawn = frame.drawn_layers(r);
        target.dirty = every_frame || opacity_changed || drawn.is_none() || target.drawn != drawn;
        target.drawn = drawn;
        if !frame.previews.is_empty() {
            mirrors.push((i, frame));
            continue;
        }
        if !target.dirty {
            target.frame = keep.then_some(frame);
            continue;
        }
        target.drawn_frames += 1;
        draws.push(r.compose(&mut target.out, &frame.scene()));
        target.frame = keep.then_some(frame);
        if opacity < 1.0 {
            fades.push(i);
        }
    }
    // Check linked pictures after all audience outputs, even when Stage
    // comes first in Settings. Missing and nested sources stay conservative.
    for (i, frame) in mirrors {
        if !targets[i].dirty && frame.previews.iter().all(|view| {
            targets.iter().any(|source| !source.screen.stage && source.screen.id == view.screen_id && !source.dirty)
        }) {
            targets[i].frame = keep.then_some(frame);
            continue;
        }
        let target = &mut targets[i];
        target.dirty = true;
        target.drawn_frames += 1;
        draws.push(r.compose(&mut target.out, &frame.scene()));
        previews.push((i, frame.previews.clone()));
        target.frame = keep.then_some(frame);
    }
    r.submit_outputs(draws);
    for i in fades {
        r.fade_output(&targets[i].out, targets[i].opacity);
    }
    for (i, list) in previews {
        let (before, rest) = targets.split_at_mut(i);
        let (me, after) = rest.split_first_mut().expect("target");
        let views: Vec<_> = list.iter().map(|preview| {
            let source = before.iter().chain(after.iter())
                .find(|t| t.screen.id == preview.screen_id)
                .map(|t| &t.out);
            preview.view(source)
        }).collect();
        r.draw_previews(&mut me.out, &views);
        if me.opacity < 1.0 { r.fade_output(&me.out, me.opacity); }
    }
}

/// Each network screen's receivers, tally and recent loss, for the API.
fn ndi_outputs(targets: &mut [Target], ndi_out: &core::ndi_out::NdiOut) -> Vec<api::pb::OutputState> {
    let now = Instant::now();
    targets
        .iter_mut()
        .filter_map(|t| {
            let (tally, dropped, recent_audio_gap) = if let Some(i) = t.ndi {
                ndi_out.state(i)
            } else {
                t.omt.as_ref()?.state()
            };
            let delivery = t.ndi.map(|i| ndi_out.delivery(i, now)).unwrap_or_default();
            Some(api::pb::OutputState {
                screen_id: t.screen.id.clone(),
                last_video_ms: delivery.0,
                pending_video_ms: delivery.1,
                receivers: tally.receivers,
                program: tally.program,
                preview: tally.preview,
                dropped,
                recent_audio_gap,
                video_overrun_permille: t.video_window.overrun(
                    now, tally.receivers > 0 || tally.program || tally.preview, dropped,
                ),
            })
        })
        .collect()
}

/// "Screen: 1 receiver, program; Broadcast: no receiver" for the reports.
fn describe_outputs(outputs: &[api::pb::OutputState], targets: &[Target]) -> String {
    outputs
        .iter()
        .map(|o| {
            let name = targets
                .iter()
                .find(|t| t.screen.id == o.screen_id)
                .map_or("?", |t| t.screen.name.as_str());
            let who = match o.receivers {
                0 => "no receiver".to_owned(),
                1 => "1 receiver".to_owned(),
                n => format!("{n} receivers"),
            };
            let bus = match (o.program, o.preview) {
                (true, true) => ", program and preview",
                (true, false) => ", program",
                (false, true) => ", preview",
                _ => "",
            };
            format!("{name}: {who}{bus}")
        })
        .collect::<Vec<_>>()
        .join("; ")
}

fn unix_now() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

fn fail(msg: &str) -> ! {
    eprintln!("{msg}");
    std::process::exit(2)
}

/// Where Bibles are looked for: --bibles, beside the program, the working folder's data/bibles, the
/// per-computer folder.
fn bible_dirs(arg: Option<String>) -> Vec<std::path::PathBuf> {
    arg.map(std::path::PathBuf::from)
        .into_iter()
        .chain(
            std::env::current_exe()
                .ok()
                .and_then(|e| Some(e.parent()?.join("bibles"))),
        )
        .chain([
            std::path::PathBuf::from("data/bibles"),
            core::settings::data_dir().join("bibles"),
        ])
        .collect()
}

/// The folder that holds spelling/ (house rules and dictionaries): beside the program, beside the
/// Bibles (data/ next to data/bibles), the working folder's data/, or the per-computer folder.
fn spelling_base(bibles: Option<String>) -> Option<std::path::PathBuf> {
    std::env::current_exe()
        .ok()
        .and_then(|e| e.parent().map(|d| d.to_path_buf()))
        .into_iter()
        .chain(bibles.and_then(|b| std::path::Path::new(&b).parent().map(|d| d.to_path_buf())))
        .chain([std::path::PathBuf::from("data"), core::settings::data_dir()])
        .find(|d| d.join("spelling/house.json").is_file())
}

#[cfg(test)]
mod tests {
    use super::*;

    // A fresh install makes its presets for "default-screen". After Settings replace that output, the
    // presets still have its row, and the editor sends it back with every save.
    #[test]
    fn a_preset_with_a_row_for_an_old_output_can_be_saved() {
        use engine::model::{Look, ScreenLook};
        let row = |id: &str| ScreenLook { screen_id: id.into(), foreground: true, ..Default::default() };
        let look = Look {
            id: "songs".into(),
            name: "Songs".into(),
            screens: vec![row("default-screen"), row("ndi-1")],
            ..Default::default()
        };
        let lib = Library { looks: vec![look.clone()], ..Default::default() };
        let cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        let screens = [Screen { id: "ndi-1".into(), ..Default::default() }];
        let mut asked = api::convert::card_look(&look);
        for s in &mut asked.screens { s.foreground = false; }
        for complete in [false, true] {
            let saved = edited_look(&cue, &screens, Some(asked.clone()), complete).unwrap();
            assert_eq!(saved.screens[0], look.screens[0], "the old output's row is untouched");
            assert!(!saved.screens[1].foreground, "the output in use is edited");
        }
        asked.screens[0].screen_id = "unknown".into();
        assert!(edited_look(&cue, &screens, Some(asked), true).is_err(), "a row the preset never had");
    }
}
