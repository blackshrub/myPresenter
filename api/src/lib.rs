//! The core's API: one WebSocket (axum on its own thread) for the Flutter UI (binary protobuf),
//! browsers and external tools (canonical proto3 JSON). Sequenced events with a replay ring of
//! [`RING`] events and a snapshot fallback, per-frame telemetry that keeps only the latest value
//! per client, and library edits checked against per-object revisions. See README.md.
//!
//! The core's side, on its own thread:
//! - [`Core::submit`] receives commands; the core applies them in order and answers each `Reply`
//!   (`impl Core for std::sync::mpsc::Sender` is provided, for a frame loop that drains a queue).
//! - [`Api`] sends events, telemetry and library snapshots; every call returns at once.

#[allow(clippy::all, missing_docs)]
pub mod pb;
pub mod convert;
pub mod bibles;
mod hub;
pub mod library;
pub mod rundown;
mod scripture;
pub mod search;
mod server;
mod song;

pub use hub::RING;
pub use library::Library;

use std::net::SocketAddr;
use std::sync::Arc;

/// Clients must send this major in Hello. Bump it (and the proto package) only for changes that are
/// not additive.
pub const PROTOCOL_MAJOR: u32 = 1;
/// Bumped for additive changes; clients and server may differ.
pub const PROTOCOL_MINOR: u32 = 98;

/// Why the online lyric check gave no answer. A new song can still be saved: it keeps a "not checked" mark.
pub const LYRICS_OFFLINE: &str = "Internet connection unavailable. Reconnect and try again.";
pub const LYRICS_UNAVAILABLE: &str = "The online lyric service is unavailable. Try again.";

/// What clients ask the core to do. Live commands mirror core::cue::Command case for case.
/// `local`: the client runs on the core's own computer (it may see the token and change settings).
#[derive(Clone, Debug, PartialEq)]
pub enum Command {
    Live(pb::LiveCommand),
    EditPresentation(pb::EditPresentation),
    EditPlanSong(pb::EditPresentation),
    /// New songs from other programs, added and saved in one step.
    AddSongs { songs: Vec<pb::Presentation>, first: bool },
    EditPlaylist(pb::EditPlaylist),
    EditTemplate(pb::EditTemplate),
    EditRundown(pb::EditRundown),
    RenameLook(pb::RenameLook),
    RenameStageLayout(pb::RenameStageLayout),
    GetSetup { local: bool },
    SetSettings { settings: pb::Settings, local: bool },
    NewToken { local: bool },
    PlayTestTone,
    /// Ends the speaker's laptop connection (core::laptop); its page can connect again.
    DisconnectLaptop,
    /// Replaces the previews connection `client` asked for; sent empty when it disconnects.
    SetPreviews { client: u64, previews: pb::SetPreviews, local: bool },
    /// The pre-service check: the core answers PlaylistCheck from a thread of its own.
    CheckPlaylist(pb::CheckPlaylist),
    CheckRundownFiles(pb::CheckPlaylist),
    /// A speaker's PDF or PPTX into a library: the core answers DeckImported from a thread of its own.
    ImportDeck(pb::ImportDeck, DeckUpdates),
    /// A picture or video copied into the imports' media folder: answered with Done (id: the copy's path).
    ImportMedia(pb::ImportMedia, DeckUpdates),
    ListPlanAttachments(pb::PlanAttachmentCard),
    ImportPlanAttachment(pb::ImportPlanAttachment, DeckUpdates),
    ListMedia { local: bool },
    SetMediaCollection(pb::SetMediaCollection),
    MediaPoster { request: pb::MediaPosterRequest, local: bool },
    RenderOutput(pb::RenderOutput),
    /// One frame of a background made of layers, off air (BackgroundPicture).
    RenderBackground(pb::RenderBackground),
    GetDeckPage(pb::GetDeckPage),
    /// A YouTube link for a segment's music, listed by yt-dlp on a thread of the core's own.
    InspectMusicLink(String),
    /// The cameras that can be chosen, looked for on a thread of the core's own (CameraList).
    FindCameras,
    /// The MIDI devices and the last key. A learning window holds the keys until it closes.
    FindControllers { client: u64, learn: bool },
    /// One line of text in each font, drawn on a thread of the core's own (FontSamplePictures).
    FontSamples(pb::FontSamples),
    /// Each display's number on it for a moment; only from the core's own computer.
    IdentifyDisplays { local: bool },
    /// A ProPresenter folder into the library store; only from the core's own computer. Answered from a thread.
    ImportProPresenter { folder: String, local: bool },
    /// The library in one of the backups (or, with test_library, the testers' copy from the update feed), live; only from the core's own computer. Answered from a thread.
    RestoreBackup { path: String, test_library: bool, local: bool },
    GetLooks,
    PresetHistory(String),
    EditDisplayPreset(Box<pb::EditDisplayPreset>),
    EditLook(pb::EditLook),
    EditStageLayout(pb::EditStageLayout),
    /// Saves or deletes a background the church made.
    EditBackground(pb::EditBackground),
    /// Where each look applies and the library's fonts: answered from a thread of the core's own.
    GetUsage,
    /// A look's slides measured in a text box with the real fonts: answered from a thread of the core's own.
    FitText(pb::FitText),
    /// A corrected lyric draft measured with the booth's output styles on the editor worker.
    ReflowSong(pb::SongProposal),
    FitScripture(pb::Presentation),
    DuplicateDisplayPreset(pb::DuplicateDisplayPreset),
    ReviewLyrics { check: pb::CheckLyrics, draft: Option<pb::Presentation> },
    /// A presentation the lyric-reference stage prepared at prep time (core::prep): its reference
    /// verdict set, the net's corrections and the adjudicator's decisions recorded in it.
    Prepared(Prepared),
    FitSavedLyrics(pb::FitSavedLyrics),
    ApplyLyricFit(Prepared),
    /// A question for the in-app assistant: the core adds what is on air and answers on `answers`.
    AskHelp { ask: pb::AskHelp, answers: HelpAnswers },
    /// The emergency checks for one symptom; answered with a Diagnosis.
    Diagnose(pb::Diagnose),
    /// System health (core::studio answers from its own thread): checked again first with `recheck`.
    GetHealth { recheck: bool, program_return: bool },
    TestSignal { local: bool, screen_id: String },
    /// Fixes the operator approved with a click; only from the core's own computer.
    ApplyFixes { fixes: pb::ApplyFixes, local: bool },
    UndoFix { id: String, local: bool },
    ApplyUpdate { local: bool, request: pb::ApplyUpdate },
    CheckForUpdates { local: bool },
    AllowNdi { local: bool },
}

/// The prepared document replaces the stored one when nothing changed since `base_revision`.
#[derive(Clone, Debug)]
pub struct Prepared {
    pub id: String,
    pub base_revision: u64,
    pub doc: Arc<engine::model::Presentation>,
    /// What changed, as listed in PresentationChanged (with their ids for Undo).
    pub corrections: Vec<engine::model::Correction>,
}

impl PartialEq for Prepared {
    fn eq(&self, other: &Self) -> bool {
        self.id == other.id && self.base_revision == other.base_revision && self.corrections == other.corrections
    }
}

/// Best-effort updates for one request. A slow UI must never hold up the
/// import worker, the Live thread, or delivery of the final response.
#[derive(Clone, Debug, Default)]
pub struct DeckUpdates(Option<(u64, tokio::sync::mpsc::Sender<pb::DeckProgress>)>);

impl DeckUpdates {
    pub fn report(&self, phase: pb::deck_progress::Phase, family: &str, completed: u32, total: u32) {
        self.send(pb::DeckProgress {
            phase: phase as i32, family: family.to_owned(), completed, total, ..Default::default()
        });
    }

    pub fn send(&self, mut update: pb::DeckProgress) {
        if let Some((request_id, tx)) = &self.0 {
            update.request_id = *request_id;
            let _ = tx.try_send(update);
        }
    }
}

impl PartialEq for DeckUpdates {
    fn eq(&self, other: &Self) -> bool {
        match (&self.0, &other.0) {
            (Some((id, tx)), Some((other_id, other_tx))) => id == other_id && tx.same_channel(other_tx),
            (None, None) => true,
            _ => false,
        }
    }
}

/// Where an assistant's answer goes: the connection that asked, in order.
#[derive(Clone, Debug)]
pub struct HelpAnswers(pub tokio::sync::mpsc::UnboundedSender<pb::HelpAnswer>);

impl HelpAnswers {
    /// False once the client is gone.
    pub fn send(&self, a: pb::HelpAnswer) -> bool {
        self.0.send(a).is_ok()
    }
}

impl PartialEq for HelpAnswers {
    fn eq(&self, other: &Self) -> bool {
        self.0.same_channel(&other.0)
    }
}

/// The core's answer to a command: Done (with the edited object's new revision, 0 for live
/// commands) or SetupInfo; or why not.
pub type Answer = pb::response::Result;
pub type Reply = tokio::sync::oneshot::Sender<Result<Answer, pb::Error>>;

/// The answer to an edit or a live command.
/// The other end of a Reply, for callers inside the core process.
pub type ReplyReceiver = tokio::sync::oneshot::Receiver<Result<Answer, pb::Error>>;

pub fn reply_channel() -> (Reply, ReplyReceiver) {
    tokio::sync::oneshot::channel()
}

/// The answer if it has come (None: not yet). A dropped reply counts as an error.
pub fn poll_reply(r: &mut ReplyReceiver) -> Option<Result<Answer, pb::Error>> {
    match r.try_recv() {
        Ok(a) => Some(a),
        Err(tokio::sync::oneshot::error::TryRecvError::Empty) => None,
        Err(tokio::sync::oneshot::error::TryRecvError::Closed) => Some(Err(library::error(pb::ErrorCode::Rejected, "no answer"))),
    }
}

pub fn done(revision: u64) -> Answer {
    Answer::Done(pb::Done { revision, ..Default::default() })
}

/// The token clients on other computers must know, shared by the server and the core's handle so
/// a new one takes effect at once.
pub(crate) struct TokenState {
    pub token: std::sync::RwLock<Option<String>>,
    /// Bumped on every change: connections that used the old token close.
    pub epoch: tokio::sync::watch::Sender<u64>,
}

/// Implemented by the core, the only writer. Called on the API thread; must not block.
pub trait Core: Send + Sync + 'static {
    fn submit(&self, command: Command, reply: Reply);
}

/// A frame loop can drain `(Command, Reply)` pairs from the matching Receiver with `try_recv`.
/// When the core is gone, the dropped reply makes clients see CORE_UNAVAILABLE.
impl Core for std::sync::mpsc::Sender<(Command, Reply)> {
    fn submit(&self, command: Command, reply: Reply) {
        let _ = self.send((command, reply));
    }
}

/// The core's handle for talking to clients. Cheap to clone; nothing blocks for longer than a
/// short lock.
#[derive(Clone)]
pub struct Api {
    hub: Arc<hub::Hub>,
    token: Arc<TokenState>,
    bibles: Bibles,
    spelling: SpellingNet,
}

/// The Bibles clients can look up; the core fills it once they have loaded.
pub type Bibles = Arc<bibles::Bibles>;

/// The spelling net every edit passes through; None until the core has loaded it (or without data).
pub type SpellingNet = tokio::sync::watch::Sender<Option<Arc<engine::spelling::net::Net>>>;

impl Api {
    /// Match the operator's Welcome to the process owning the local profile.
    pub fn session(&self) -> &str {
        &self.hub.session
    }

    /// A new library snapshot, with the event that describes the change when there is one
    /// (`None` for a reload: reconnecting clients then get a snapshot anyway).
    pub fn library(&self, library: &Library, change: impl IntoIterator<Item = pb::event::Kind>) -> u64 {
        self.hub.library(library, change)
    }

    /// The whole library replaced while running (an import, a restored backup, outputs set up again):
    /// every connected client gets it as a new snapshot.
    pub fn reload(&self, library: &Library) {
        self.hub.reload(library)
    }

    /// Applies an edit command to the core's library and publishes the result (snapshot and event).
    /// Returns None for live and setup commands, which the core handles.
    pub fn apply_edit(&self, library: &mut Library, command: &Command) -> Option<Result<pb::Done, pb::Error>> {
        self.apply_edit_if(library, command, |_| true)
    }

    /// Apply and publish an edit for an in-memory library.
    pub fn apply_edit_if(
        &self, library: &mut Library, command: &Command,
        preserves_live: impl FnOnce(&engine::model::Presentation) -> bool,
    ) -> Option<Result<pb::Done, pb::Error>> {
        let result = self.stage_edit_if(library, command, preserves_live)?;
        Some(result.map(|(events, done)| {
            self.library(library, events);
            done
        }))
    }

    /// Validate an edit against a private snapshot. A persistent booth publishes
    /// the snapshot and its events together only after the writer commits it.
    pub fn stage_edit_if(
        &self, library: &mut Library, command: &Command,
        preserves_live: impl FnOnce(&engine::model::Presentation) -> bool,
    ) -> Option<Result<rundown::Applied, pb::Error>> {
        let applied = match command {
            Command::EditPresentation(e) => {
                let net = self.spelling_net();
                let bibles = self.bibles.scripture_in_memory();
                let refs: Vec<&engine::bible::Bible> = bibles.iter().map(|b| b.as_ref()).collect();
                let spelling = net.as_deref().map(|net| library::Spelling { net, bibles: &refs });
                library.apply_presentation_if(e, spelling.as_ref(), preserves_live)
            }
            Command::AddSongs { songs, .. } => return Some(Ok((
                songs.iter().map(|song| library.add(convert::presentation_back(song))).collect(), pb::Done::default(),
            ))),
            Command::EditPlaylist(e) => library.apply_playlist(e),
            Command::Prepared(p) | Command::ApplyLyricFit(p) => library.apply_prepared(p),
            Command::RenameLook(r) => library.rename_look(r),
            Command::RenameStageLayout(r) => library.rename_stage_layout(r),
            Command::EditTemplate(e) => return Some(library.apply_template(e)),
            Command::EditRundown(e) => return Some(library.apply_rundown(e)),
            _ => return None, // live and setup commands are the core's
        };
        Some(applied.map(|(kind, revision)| (vec![kind], pb::Done { revision, ..Default::default() })))
    }

    /// A reliable, sequenced event; returns its seq.
    pub fn event(&self, kind: pb::event::Kind) -> u64 {
        self.hub.emit(kind)
    }

    /// Shorthand for a core::cue::Event.
    pub fn live(&self, kind: pb::live_event::Kind) -> u64 {
        self.event(pb::event::Kind::Live(pb::LiveEvent { kind: Some(kind) }))
    }

    /// The spelling net, once loaded (the prep job runs it on its own thread).
    pub fn spelling_net(&self) -> Option<Arc<engine::spelling::net::Net>> {
        self.spelling.borrow().clone()
    }

    /// Held spelling suggestions for one presentation of `library`, as GetSuggestions answers them;
    /// empty without the spelling rules.
    pub fn suggestions(&self, library: &Library, id: &str) -> Vec<pb::Correction> {
        let (Some(net), Some(entry)) = (self.spelling_net(), library.presentation(id)) else { return Vec::new() };
        let bibles = if engine::spelling::net::needs_bibles(&entry.doc) { self.bibles.scripture() } else { Vec::new() };
        let refs: Vec<&engine::bible::Bible> = bibles.iter().map(|b| b.as_ref()).collect();
        engine::spelling::net::suggestions(&net, &entry.doc, &refs).iter().map(convert::correction).collect()
    }

    /// The first Bible on the list, "TB" at the church; empty while they load.
    pub fn first_bible(&self) -> String {
        self.bibles.list().first().map(|b| b.abbreviation.clone()).unwrap_or_default()
    }

    /// A passage as LookupScripture answers it (the label and verses), or why not.
    pub fn lookup_scripture(&self, bible: &str, reference: &str) -> Result<pb::Scripture, pb::Error> {
        match scripture::lookup(&self.bibles, &pb::LookupScripture { bible: bible.to_owned(), reference: reference.to_owned() })? {
            pb::response::Result::Scripture(s) => Ok(s),
            _ => Err(library::error(pb::ErrorCode::Rejected, "lookup answered something else")),
        }
    }

    /// The spelling net (docs/text/spelling.md): from now on every edit passes through it.
    pub fn set_spelling(&self, net: engine::spelling::net::Net) {
        self.spelling.send_replace(Some(Arc::new(net)));
    }

    /// The Bibles clients can look up and make slides from.
    pub fn set_bibles(&self, bibles: Vec<engine::bible::Bible>) {
        self.bibles.set(bibles);
    }

    /// The folder for Bibles that are added in the app.
    pub fn set_bible_folder(&self, folder: std::path::PathBuf) {
        self.bibles.set_folder(folder);
    }

    /// How to get the zip of a free Bible, from its id.
    pub fn set_bible_source(&self, get: impl Fn(&str) -> Result<Vec<u8>, String> + Send + Sync + 'static) {
        self.bibles.set_source(Box::new(get));
    }

    /// The same from their files: each text is read when it is asked for.
    pub fn set_bible_files(&self, files: Vec<(pb::BibleInfo, std::path::PathBuf)>) {
        self.bibles.set_files(files);
    }

    /// A new token for clients on other computers (None: none needed). Connections that used the old
    /// one close; clients on this computer are not affected.
    pub fn set_token(&self, token: Option<String>) {
        *self.token.token.write().expect("token") = token.filter(|t| !t.is_empty());
        self.token.epoch.send_modify(|e| *e += 1);
    }

    /// Once per frame. Clients are woken only when something besides frame, time and wall clock changed.
    pub fn telemetry(&self, telemetry: pb::Telemetry) {
        self.hub.telemetry(telemetry)
    }
}

/// An immutable set of the slide images for the current card. The phone can request
/// only a numeric position. Decoding runs away from the Live thread.
pub struct PhoneAlbum {
    pub id: String,
    pub labels: Vec<String>,
    pub image: Box<dyn Fn(usize) -> Option<Vec<u8>> + Send + Sync>,
}

#[derive(Clone)]
pub struct PhoneView {
    pub album: Arc<PhoneAlbum>,
    pub current: usize,
    pub next: Option<usize>,
}

impl PhoneView {
    pub async fn thumbnail(&self, index: usize) -> Option<Vec<u8>> {
        if self.album.labels.get(index)?.is_empty() { return None; }
        let album = self.album.clone();
        tokio::task::spawn_blocking(move || (album.image)(index)).await.ok()?
    }
}

/// Step commands and slide positions stay separate from image transfers.
pub struct PhoneRelay {
    /// Public speaker invitations follow one rundown occurrence, including the continuation after a clip.
    pub card: Option<(String, String)>,
    pub presentation: Option<String>,
    pub digest: String,
    pub incoming: tokio::sync::mpsc::Sender<String>,
    pub outgoing: tokio::sync::mpsc::Receiver<String>,
    pub pictures: tokio::sync::watch::Receiver<Option<PhoneView>>,
}

pub trait BoothAccess: Send + Sync + 'static {
    fn status(&self) -> pb::BoothAccess;
    fn plan_sync(&self) -> pb::PlanSync { pb::PlanSync::default() }
    fn share_deck(&self, _doc: &engine::model::Presentation) -> bool { false }
    fn speaker_address(&self, _card: &(String, String)) -> Option<String> { None }
    fn deck_address(&self, _id: &str) -> Option<String> { None }
    fn phone_album(&self, _doc: &engine::model::Presentation, _live: &pb::Telemetry) -> Option<PhoneAlbum> { None }
    fn route_phone(&self, _relay: PhoneRelay) -> Option<String> { None }
    fn update(&self, change: pb::SetBoothAccess) -> Result<pb::BoothAccess, pb::Error>;
}

pub struct Config {
    pub addr: SocketAddr,
    /// Clients must prove they know this token (see AuthChallenge in the .proto); None: no token.
    pub token: Option<String>,
    /// Clients on this computer are not asked for the token: they could read it from the settings
    /// file anyway, and the operator UI and test tools connect locally.
    pub trust_loopback: bool,
    /// Socket send buffer per client. Telemetry that does not fit waits in a one-message slot that
    /// newer telemetry overwrites, so this bounds how stale a slow client's view can get.
    pub send_buffer: u32,
    pub booth_access: Option<Arc<dyn BoothAccess>>,
}

impl Default for Config {
    fn default() -> Self {
        Config { addr: SocketAddr::from(([0, 0, 0, 0], 4710)), token: None, trust_loopback: true, send_buffer: 64 * 1024, booth_access: None }
    }
}

/// The running server. Dropping it stops the thread and closes every connection.
pub struct Server {
    /// Where it listens now.
    pub addr: SocketAddr,
    stop: Option<tokio::sync::oneshot::Sender<()>>,
    thread: Option<std::thread::JoinHandle<()>>,
    rebinds: tokio::sync::mpsc::UnboundedSender<Rebind>,
}

struct Rebind {
    addr: SocketAddr,
    before_switch: Box<dyn Fn() -> Result<(), String> + Send>,
    answer: std::sync::mpsc::Sender<std::io::Result<SocketAddr>>,
}

impl Rebind {
    fn bind(&self, send_buffer: u32) -> std::io::Result<tokio::net::TcpListener> {
        let listener = bind(self.addr, send_buffer)?;
        (self.before_switch)().map_err(std::io::Error::other)?;
        Ok(listener)
    }
}

impl Server {
    /// Listens on `addr` instead, while running. The new address is bound before the old one
    /// closes; connected clients finish what they asked and are then closed with the new address as
    /// the reason (close code 4001), so they can connect again there. When only the interface
    /// changes and the old socket holds the port, the old one goes first; if the new bind fails
    /// either way, the server keeps (or takes back) the old address and the error is returned.
    pub fn rebind(&mut self, addr: SocketAddr) -> std::io::Result<SocketAddr> {
        self.rebind_with(addr, || Ok(()))
    }

    /// Run a short local settings change on the API thread once the new socket is bound,
    /// before publishing its address. On failure keep or restore the previous listener.
    pub fn rebind_with(
        &mut self,
        addr: SocketAddr,
        before_switch: impl Fn() -> Result<(), String> + Send + 'static,
    ) -> std::io::Result<SocketAddr> {
        let (answer, answered) = std::sync::mpsc::channel();
        let request = Rebind { addr, before_switch: Box::new(before_switch), answer };
        self.rebinds.send(request).map_err(|_| std::io::Error::other("the API thread has ended"))?;
        let bound = answered.recv().map_err(|_| std::io::Error::other("the API thread has ended"))??;
        self.addr = bound;
        Ok(bound)
    }
}

fn bind(addr: SocketAddr, send_buffer: u32) -> std::io::Result<tokio::net::TcpListener> {
    let socket = if addr.is_ipv4() { tokio::net::TcpSocket::new_v4()? } else { tokio::net::TcpSocket::new_v6()? };
    // On Windows SO_REUSEADDR can let two running booths share the same endpoint.
    #[cfg(not(windows))]
    socket.set_reuseaddr(true)?;
    socket.set_send_buffer_size(send_buffer)?; // accepted sockets inherit it
    socket.bind(addr)?;
    socket.listen(64)
}

impl Drop for Server {
    fn drop(&mut self) {
        if let Some(stop) = self.stop.take() {
            let _ = stop.send(());
        }
        if let Some(t) = self.thread.take() {
            let _ = t.join();
        }
    }
}

/// A new random token: 20 characters of base32 in groups of four (100 bits), easy to type into a
/// control surface or a phone.
pub fn new_token() -> String {
    const A: &[u8; 32] = b"ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // no I, O, 0, 1
    let mut b = [0u8; 20];
    getrandom::fill(&mut b).expect("the OS random source");
    let s: String = b.iter().map(|x| A[(*x & 31) as usize] as char).collect();
    s.as_bytes().chunks(4).map(|c| std::str::from_utf8(c).expect("ascii")).collect::<Vec<_>>().join("-")
}

/// A new random id for a presentation made here (UUID version 4 form).
pub fn new_id() -> String {
    let mut b = [0u8; 16];
    getrandom::fill(&mut b).expect("the OS random source");
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    let h: String = b.iter().map(|x| format!("{x:02x}")).collect();
    format!("{}-{}-{}-{}-{}", &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..])
}

/// The answer a client sends to an AuthChallenge (see the .proto).
pub fn auth_response(token: &str, salt: &str, challenge: &str) -> String {
    use base64::Engine as _;
    use sha2::Digest as _;
    let b64 = base64::engine::general_purpose::STANDARD;
    let secret = b64.encode(sha2::Sha256::digest(format!("{token}{salt}").as_bytes()));
    b64.encode(sha2::Sha256::digest(format!("{secret}{challenge}").as_bytes()))
}

/// Starts the server on its own thread. Returns once the socket listens (or failed to).
pub fn start(config: Config, library: &Library, core: Arc<dyn Core>) -> std::io::Result<(Api, Server)> {
    let hub = Arc::new(hub::Hub::new(library.clone()));
    let token = Arc::new(TokenState {
        token: std::sync::RwLock::new(config.token.clone().filter(|t| !t.is_empty())),
        epoch: tokio::sync::watch::channel(0).0,
    });
    let bibles: Bibles = Arc::default();
    let spelling = SpellingNet::new(None);
    let moved = Arc::new(tokio::sync::watch::channel(String::new()).0);
    let app = server::App { hub: hub.clone(), core, phone_slot: Arc::new(tokio::sync::Semaphore::new(1)), canva_phone: Default::default(), token: token.clone(), trust_loopback: config.trust_loopback, bibles: bibles.clone(), spelling: spelling.clone(), search: Arc::default(), moved: moved.clone(), booth_access: config.booth_access.clone() };
    let (ready, listening) = std::sync::mpsc::channel();
    let (stop, mut stopped) = tokio::sync::oneshot::channel::<()>();
    let (rebinds, mut rebind_rx) = tokio::sync::mpsc::unbounded_channel::<Rebind>();
    let thread = std::thread::Builder::new().name("api".into()).spawn(move || {
        let rt = match tokio::runtime::Builder::new_current_thread().enable_all().build() {
            Ok(rt) => rt,
            Err(e) => return drop(ready.send(Err(e))),
        };
        rt.block_on(async move {
            let first = match bind(config.addr, config.send_buffer).and_then(|l| l.local_addr().map(|a| (l, a))) {
                Ok((l, addr)) => {
                    let _ = ready.send(Ok(addr));
                    l
                }
                Err(e) => return drop(ready.send(Err(e))),
            };
            server::start_canva_phone(&app);
            let service = server::router(app).into_make_service_with_connect_info::<SocketAddr>();
            let mut old_at: Option<SocketAddr> = None;
            let mut listener = Some(first);
            let mut retry: Option<Rebind> = None;
            'serve: loop {
                use axum::serve::ListenerExt;
                use std::future::IntoFuture;
                if let Some(request) = retry.take() {
                    // the old listener is gone (it held the port): bind now, or take the old address back
                    match request.bind(config.send_buffer) {
                        Ok(l) => {
                            let at = l.local_addr().unwrap_or(request.addr);
                            listener = Some(l);
                            let _ = request.answer.send(Ok(at));
                            moved.send_replace(at.to_string());
                        }
                        Err(e) => {
                            listener = old_at.and_then(|a| bind(a, config.send_buffer).ok());
                            let _ = request.answer.send(Err(e));
                        }
                    }
                }
                let Some(l) = listener.take() else { break };
                let now_at = l.local_addr().ok();
                let serving = axum::serve(l.tap_io(|s| { let _ = s.set_nodelay(true); }), service.clone()).into_future();
                tokio::pin!(serving);
                loop {
                    tokio::select! {
                        _ = &mut serving => break 'serve,
                        _ = &mut stopped => break 'serve,
                        Some(request) = rebind_rx.recv() => match request.bind(config.send_buffer) {
                            // bound while the old one still serves; the old one closes when `serving` goes
                            Ok(l) => {
                                let at = l.local_addr().unwrap_or(request.addr);
                                listener = Some(l);
                                let _ = request.answer.send(Ok(at));
                                moved.send_replace(at.to_string()); // connected clients close with the new address
                                break;
                            }
                            Err(e) if e.kind() == std::io::ErrorKind::AddrInUse && now_at.is_some_and(|o| o.port() == request.addr.port()) => {
                                // only the interface changes (127.0.0.1 to 0.0.0.0) and the old socket holds the port
                                retry = Some(request);
                                break;
                            }
                            Err(e) => {
                                let _ = request.answer.send(Err(e)); // the old address stays
                            }
                        },
                    }
                }
                old_at = now_at;
            }
        });
    })?;
    let addr = listening.recv().map_err(|_| std::io::Error::other("api thread ended before listening"))??;
    Ok((Api { hub, token, bibles, spelling }, Server { addr, stop: Some(stop), thread: Some(thread), rebinds }))
}
