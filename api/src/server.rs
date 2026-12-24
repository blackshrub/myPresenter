//! The WebSocket server (axum, on its own thread and current-thread tokio runtime). One task per
//! client: Hello, then Welcome and a replay or snapshot, then events, responses and telemetry.

mod phone;

use crate::hub::{Hub, Start};
use crate::library::{Library, error};
use crate::pb::{self, ErrorCode, server_message::Msg};
use crate::{Command, Core, PROTOCOL_MAJOR, PROTOCOL_MINOR, convert};
use axum::extract::ws::{Message, WebSocket, WebSocketUpgrade};
use axum::extract::{ConnectInfo, RawQuery, State};
use axum::http::{HeaderMap, StatusCode, header};
use axum::response::IntoResponse;
use futures_util::SinkExt;
use prost::Message as _;
use std::sync::{Arc, OnceLock};
use std::time::Duration;
use tokio::sync::{broadcast, mpsc, oneshot};

const HELLO_TIMEOUT: Duration = Duration::from_secs(10);
const CORE_TIMEOUT: Duration = Duration::from_secs(5);
/// A check renders every slide of a playlist (and samples its background videos).
const CHECK_TIMEOUT: Duration = Duration::from_secs(120);
/// A deck's pictures: a 60-page PDF or a PPTX through our renderer takes seconds, PowerPoint longer.
const IMPORT_TIMEOUT: Duration = Duration::from_secs(300);
/// A whole ProPresenter library with the spelling net: about a minute for the church's 1,340 presentations.
const PROPRESENTER_TIMEOUT: Duration = Duration::from_secs(600);
/// A health check reads vMix and OBS (2 s timeouts each) and may apply fixes first.
const HEALTH_TIMEOUT: Duration = Duration::from_secs(30);

#[derive(Clone, Copy, PartialEq, Debug)]
enum Format {
    Binary,
    Json,
}

#[derive(Clone)]
pub(crate) struct App {
    pub hub: Arc<Hub>,
    pub core: Arc<dyn Core>,
    pub phone_slot: Arc<tokio::sync::Semaphore>,
    pub canva_phone: Arc<phone::Supervisor>,
    pub token: Arc<crate::TokenState>,
    pub trust_loopback: bool,
    pub bibles: crate::Bibles,
    pub spelling: crate::SpellingNet,
    // Admit one search at a time without occupying a blocking thread per
    // queued query. The socket loop must stay free for Live and telemetry.
    pub search: Arc<tokio::sync::Mutex<crate::search::Index>>,
    pub booth_access: Option<Arc<dyn crate::BoothAccess>>,
    /// The address the API moved to: connected clients finish what they asked, then close with
    /// [`MOVED`] and the new address as the reason.
    pub moved: Arc<tokio::sync::watch::Sender<String>>,
}

/// Close code for "the API listens elsewhere now: connect again there" (the reason is host:port).
pub const MOVED: u16 = 4001;

pub(crate) fn start_canva_phone(app: &App) {
    if app.booth_access.is_some() { tokio::spawn(phone::follow(app.clone())); }
}

pub(crate) fn router(app: App) -> axum::Router {
    axum::Router::new().route("/", axum::routing::get(upgrade)).route("/api", axum::routing::get(upgrade)).with_state(app)
}

async fn upgrade(State(app): State<App>, ConnectInfo(peer): ConnectInfo<std::net::SocketAddr>, RawQuery(q): RawQuery, headers: HeaderMap, ws: WebSocketUpgrade) -> axum::response::Response {
    // Browser sessions go through the access gateway. An Origin header never grants the local trust
    // given to the native operator and local tools on loopback.
    if headers.contains_key(header::ORIGIN) {
        return StatusCode::FORBIDDEN.into_response();
    }
    let forced = q.as_deref().and_then(|q| q.split('&').find_map(|kv| kv.strip_prefix("format="))).map(|f| if f == "json" { Format::Json } else { Format::Binary });
    ws.on_upgrade(move |socket| async move {
        let _ = client(app, socket, forced, peer).await; // a dropped connection is not an error worth reporting
    })
}

/// The id of a JSON request that did not decode (an enum value from a newer schema, a typo), so the
/// client's wait for that response ends; 0 when even that is unreadable.
fn request_id(frame: &Message) -> u64 {
    let Message::Text(t) = frame else { return 0 };
    let v: serde_json::Value = serde_json::from_str(t.as_str()).unwrap_or_default();
    match &v["request"]["id"] {
        serde_json::Value::String(s) => s.parse().unwrap_or(0),
        n => n.as_u64().unwrap_or(0),
    }
}

fn decode(frame: &Message) -> Option<pb::ClientMessage> {
    match frame {
        Message::Binary(b) => pb::ClientMessage::decode(&b[..]).ok(),
        Message::Text(t) => serde_json::from_str(t.as_str()).ok(),
        _ => None,
    }
}

fn encode(f: Format, msg: Msg) -> Message {
    encode_message(f, &pb::ServerMessage { msg: Some(msg) })
}

fn encode_message(f: Format, m: &pb::ServerMessage) -> Message {
    match f {
        Format::Binary => Message::Binary(m.encode_to_vec().into()),
        Format::Json => Message::Text(serde_json::to_string(m).expect("pbjson serializes every message").into()),
    }
}

/// One wire packet per subscribed format, built lazily on the server thread.
/// The core publishes only the typed state. A slow socket retains its packet,
/// never a queue of old telemetry frames.
pub(crate) struct TelemetryFrame {
    message: pb::ServerMessage,
    binary: OnceLock<Message>,
    json: OnceLock<Message>,
}

impl std::ops::Deref for TelemetryFrame {
    type Target = pb::Telemetry;
    fn deref(&self) -> &Self::Target {
        let Some(Msg::Telemetry(t)) = &self.message.msg else { unreachable!() };
        t
    }
}

impl TelemetryFrame {
    pub(crate) fn new(t: pb::Telemetry) -> Self {
        Self {
            message: pb::ServerMessage { msg: Some(Msg::Telemetry(t)) },
            binary: OnceLock::new(),
            json: OnceLock::new(),
        }
    }

    fn packet(&self, format: Format, paired: Option<phone::StateCode>, shared: bool) -> Message {
        // Pairing can change between sends of the very same frame. Never publish
        // a version with one operator's phone status to another operator.
        if (paired.is_some() || shared) && self.deck_navigation.is_some() {
            let mut value = (**self).clone();
            if let Some(nav) = &mut value.deck_navigation {
                if let Some(phase) = paired {
                    nav.phone_connected = phase == phone::StateCode::Connected;
                    nav.phone_waiting = phase == phone::StateCode::Waiting;
                }
                nav.phone_connected |= shared;
            }
            return encode(format, Msg::Telemetry(value));
        }
        let slot = match format { Format::Binary => &self.binary, Format::Json => &self.json };
        slot.get_or_init(|| encode_message(format, &self.message)).clone()
    }
}

fn catalogue(lib: &Library, preparation: bool) -> Vec<pb::PresentationSummary> {
    if !preparation { return lib.summaries(); }
    lib.presentations().map(|entry| {
        let mut item = convert::summary(&entry.doc, entry.revision);
        let library = crate::rundown::planning_library(&entry.doc);
        if library != item.library { item.library = library.into(); }
        item
    }).collect()
}

fn snapshot(lib: &Library, seq: u64, preparation: bool) -> Msg {
    Msg::Snapshot(pb::Snapshot {
        seq,
        presentations: catalogue(lib, preparation),
        playlists: lib.playlist_tree(),
        screens: (*lib.screens).clone(),
        looks: (*lib.looks).clone(),
        timers: (*lib.timers).clone(),
        stage_layouts: (*lib.stage_layouts).clone(),
        audio_playlists: (*lib.audio_playlists).clone(),
        templates: lib.templates(),
        rundowns: lib.rundowns(),
    })
}

fn failure(id: u64, e: pb::Error) -> Msg {
    Msg::Response(pb::Response { id, result: Some(pb::response::Result::Error(e)) })
}

/// Asks for the token unless the client is on this computer (when that is trusted). True: let it in.
async fn authenticate(app: &App, ws: &mut WebSocket, format: Format, peer: std::net::SocketAddr) -> Result<bool, axum::Error> {
    let token = app.token.token.read().expect("token").clone();
    let Some(token) = token.as_deref() else { return Ok(true) };
    if app.trust_loopback && peer.ip().to_canonical().is_loopback() {
        return Ok(true);
    }
    use base64::Engine as _;
    let fresh = || {
        let mut b = [0u8; 24];
        getrandom::fill(&mut b).expect("the OS random source");
        base64::engine::general_purpose::STANDARD.encode(b)
    };
    let (salt, challenge) = (fresh(), fresh());
    ws.send(encode(format, Msg::AuthChallenge(pb::AuthChallenge { salt: salt.clone(), challenge: challenge.clone() }))).await?;
    let answer = match tokio::time::timeout(HELLO_TIMEOUT, ws.recv()).await {
        Ok(Some(Ok(m))) => match decode(&m).and_then(|m| m.msg) {
            Some(pb::client_message::Msg::Authenticate(a)) => a.response,
            _ => String::new(),
        },
        _ => String::new(),
    };
    let want = crate::auth_response(token, &salt, &challenge);
    // compared in constant time: a timing difference must not reveal how much of the answer was right
    let same = answer.len() == want.len() && answer.bytes().zip(want.bytes()).fold(0u8, |acc, (a, b)| acc | (a ^ b)) == 0;
    if !same {
        ws.send(encode(format, failure(0, error(ErrorCode::Unauthorized, "wrong or missing token")))).await?;
    }
    Ok(same)
}

async fn client(app: App, mut ws: WebSocket, forced: Option<Format>, peer: std::net::SocketAddr) -> Result<(), axum::Error> {
    let mut moved = app.moved.subscribe();
    let Ok(Some(Ok(first))) = tokio::time::timeout(HELLO_TIMEOUT, ws.recv()).await else { return Ok(()) };
    let format = forced.unwrap_or(if matches!(first, Message::Text(_)) { Format::Json } else { Format::Binary });
    let hello = match decode(&first).and_then(|m| m.msg) {
        Some(pb::client_message::Msg::Hello(h)) => h,
        _ => return ws.send(encode(format, failure(0, error(ErrorCode::BadRequest, "the first message must be a Hello")))).await,
    };
    if hello.protocol_major != PROTOCOL_MAJOR {
        let e = error(ErrorCode::UnsupportedProtocol, format!("server speaks protocol {PROTOCOL_MAJOR}.{PROTOCOL_MINOR}, client {}.{}", hello.protocol_major, hello.protocol_minor));
        return ws.send(encode(format, failure(0, e))).await;
    }
    let local = peer.ip().to_canonical().is_loopback();
    // its previews stop however the connection ends
    static CLIENTS: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
    let id = CLIENTS.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    struct Gone(Arc<dyn Core>, u64);
    impl Drop for Gone {
        fn drop(&mut self) {
            self.0.submit(Command::SetPreviews { client: self.1, previews: Default::default(), local: true }, oneshot::channel().0);
        }
    }
    let _gone = Gone(app.core.clone(), id);
    // a client that had to show the token is disconnected when the token changes
    let mut epoch = app.token.epoch.subscribe();
    let by_token = !(app.trust_loopback && local) && app.token.token.read().expect("token").is_some();
    if !authenticate(&app, &mut ws, format, peer).await? {
        return Ok(());
    }

    let after = (!hello.resume_session.is_empty()).then_some(hello.resume_after_seq);
    let (seq, start, mut events, mut reloads) = app.hub.subscribe(&hello.resume_session, after);
    let welcome = pb::Welcome { protocol_major: PROTOCOL_MAJOR, protocol_minor: PROTOCOL_MINOR, session: app.hub.session.clone(), seq, resumed: matches!(start, Start::Replay(_)), read_only: false, web_previews: false };
    ws.feed(encode(format, Msg::Welcome(welcome))).await?;
    let preparation = hello.client == "myPlan";
    match start {
        Start::Replay(missed) => {
            for e in missed {
                ws.feed(encode(format, Msg::Event((*e).clone()))).await?;
            }
        }
        Start::Snapshot(lib, seq) => ws.feed(encode(format, snapshot(&lib, seq, preparation))).await?,
    }
    ws.flush().await?;

    let mut phone = None::<phone::Phone>;
    let mut shared_phone = app.canva_phone.connected.subscribe();
    let mut phone_status = tokio::sync::watch::channel(phone::StateCode::Off).1;
    let mut telemetry = app.hub.watch_telemetry();
    telemetry.mark_changed(); // the current state goes out first
    let mut draining = false;
    // requests whose response has not gone out yet: a move waits for them (at most a second)
    let mut pending = 0usize;
    let mut closing: Option<(tokio::time::Instant, String)> = None;
    let (responses, mut answered) = mpsc::unbounded_channel::<pb::Response>();
    let (help, mut helped) = mpsc::unbounded_channel::<pb::HelpAnswer>();
    let help = crate::HelpAnswers(help);
    let (progress, mut progressed) = mpsc::channel(8);
    loop {
        // While a send waits on a slow client, nothing is read here: telemetry keeps only its latest
        // value, events wait in the broadcast buffer (a client too far behind gets a snapshot).
        // Biased: an edit's event goes out before its response.
        if let Some((deadline, to)) = &closing {
            if (!draining && pending == 0) || tokio::time::Instant::now() >= *deadline {
                let close = axum::extract::ws::CloseFrame { code: MOVED, reason: to.clone().into() };
                let _ = ws.send(Message::Close(Some(close))).await;
                return Ok(());
            }
        }
        let deadline = closing.as_ref().map_or_else(tokio::time::Instant::now, |c| c.0);
        tokio::select! {
            biased;
            Ok(()) = epoch.changed(), if by_token => {
                let _ = ws.send(encode(format, failure(0, error(ErrorCode::Unauthorized, "the token changed; connect again with the new one")))).await;
                return Ok(());
            }
            Ok(()) = moved.changed(), if closing.is_none() => {
                let to = moved.borrow_and_update().clone();
                closing = Some((tokio::time::Instant::now() + Duration::from_secs(1), to));
                // The move notification can win the select over a request
                // already in the socket. Let the reactor publish readiness,
                // then drain available frames only. Never reopen the read side.
                draining = true;
                tokio::task::yield_now().await;
            }
            () = tokio::time::sleep_until(deadline), if closing.is_some() => {}
            Ok(()) = reloads.changed() => {
                // as after a lag: a new subscription and the library whole
                let (_, start, rx, updates) = app.hub.subscribe("", None);
                events = rx;
                reloads = updates;
                if let Start::Snapshot(lib, seq) = start {
                    ws.send(encode(format, snapshot(&lib, seq, preparation))).await?;
                }
            }
            ev = events.recv() => match ev {
                Ok(e) => ws.send(encode(format, Msg::Event((*e).clone()))).await?,
                Err(broadcast::error::RecvError::Lagged(_)) => {
                    let (_, start, rx, updates) = app.hub.subscribe("", None);
                    events = rx;
                    reloads = updates;
                    if let Start::Snapshot(lib, seq) = start {
                        ws.send(encode(format, snapshot(&lib, seq, preparation))).await?;
                    }
                }
                Err(broadcast::error::RecvError::Closed) => return Ok(()),
            },
            Some(r) = answered.recv() => {
                pending = pending.saturating_sub(1);
                ws.send(encode(format, Msg::Response(r))).await?
            }
            Some(p) = progressed.recv() => ws.send(encode(format, Msg::DeckProgress(p))).await?,
            Some(h) = helped.recv() => ws.send(encode(format, Msg::Help(h))).await?,
            Ok(()) = shared_phone.changed() => telemetry.mark_changed(),
            Ok(()) = phone_status.changed(), if phone.is_some() => {
                if *phone_status.borrow_and_update() == phone::StateCode::Off { phone = None; }
                telemetry.mark_changed();
            }
            Ok(()) = telemetry.changed(), if hello.telemetry => {
                let latest = telemetry.borrow_and_update().clone();
                if let Some(t) = latest {
                    let nav = t.deck_navigation.as_ref();
                    let paired = nav.filter(|n| phone.as_ref().is_some_and(|p| p.matches(&n.token)))
                        .map(|_| *phone_status.borrow());
                    let shared = nav.is_some_and(|n| shared_phone.borrow().as_ref() == Some(&n.token));
                    let packet = t.packet(format, paired, shared);
                    drop(t);
                    ws.send(packet).await?;
                }
            }
            frame = ws.recv(), if closing.is_none() || draining => match frame {
                Some(Ok(Message::Close(_))) | None | Some(Err(_)) => return Ok(()),
                Some(Ok(m @ (Message::Binary(_) | Message::Text(_)))) => match decode(&m).and_then(|m| m.msg) {
                    Some(pb::client_message::Msg::Request(req)) => {
                        // The booth can issue revision 1 again after restart.
                        // Check before queueing any write to the original PPTX.
                        if let Some(pb::request::Body::ImportDeck(deck)) = &req.body
                            && deck.edit_base != 0
                            && (hello.protocol_minor >= 63 || !deck.edit_session.is_empty())
                            && deck.edit_session != app.hub.session
                        {
                            ws.send(encode(format, failure(req.id, error(ErrorCode::Rejected, "PPTX_CHANGED")))).await?;
                            continue;
                        }
                        // A visit token and page number can both repeat after Back.
                        // Older clients can omit the guard outside a rundown.
                        if hello.protocol_minor >= 63
                            && let Some(pb::request::Body::Live(cmd)) = &req.body
                            && matches!(cmd.cmd, Some(pb::live_command::Cmd::DeckStep(_)))
                            && cmd.expected.as_ref().and_then(|target| target.from_position).is_none()
                        {
                            ws.send(encode(format, failure(req.id, error(ErrorCode::BadRequest,
                                "Use the current live position for a slide remote step.")))).await?;
                            continue;
                        }
                        if let Some(pb::request::Body::DeckPhone(pair)) = &req.body
                            && local && !preparation && hello.telemetry {
                            let result = phone::handle(&app, pair, &mut phone, &mut phone_status).await;
                            ws.send(encode(format, Msg::Response(pb::Response {id:req.id, result:Some(result)}))).await?;
                            telemetry.mark_changed();
                            continue;
                        }
                        pending += 1;
                        let progress_supported = match &req.body {
                            Some(pb::request::Body::ImportMedia(_)) => hello.protocol_minor >= 60,
                            Some(pb::request::Body::ImportDeck(d)) if !d.drive_url.is_empty() => hello.protocol_minor >= 60,
                            Some(pb::request::Body::ImportDeck(d)) if !d.canva_url.is_empty() || d.refresh_canva =>
                                hello.protocol_minor >= 56,
                            Some(pb::request::Body::ImportDeck(_) | pb::request::Body::ImportPlanAttachment(_)) =>
                                hello.protocol_minor >= 54,
                            _ => false,
                        };
                        let updates = crate::DeckUpdates(progress_supported.then(|| (req.id, progress.clone())));
                        let (app, responses, help) = (app.clone(), responses.clone(), help.clone());
                        tokio::spawn(async move {
                            let _ = responses.send(request(&app, req, local, id, &help, preparation, updates).await);
                        });
                    }
                    _ => ws.send(encode(format, failure(request_id(&m), error(ErrorCode::BadRequest, "expected a Request")))).await?,
                },
                Some(Ok(_)) => {} // ping and pong are answered by the socket itself
            },
            () = std::future::ready(()), if draining => draining = false,
        }
    }
}

async fn request(app: &App, req: pb::Request, local: bool, client: u64, help: &crate::HelpAnswers, preparation: bool, updates: crate::DeckUpdates) -> pb::Response {
    use pb::request::Body;
    use pb::response::Result as R;
    let result = match req.body {
        None => Err(error(ErrorCode::BadRequest, "empty request")),
        Some(Body::DeckPhone(_)) => Err(error(ErrorCode::Rejected, "Pair a phone from the Live workspace.")),
        Some(Body::ListPresentations(_)) => {
            let (lib, seq) = app.hub.snapshot();
            Ok(R::Presentations(pb::PresentationList { items: catalogue(&lib, preparation), seq }))
        }
        Some(Body::GetPresentation(g)) => {
            let (lib, _) = app.hub.snapshot();
            match lib.presentation(&g.id) {
                Some(e) => Ok(R::Presentation(pb::PresentationDoc { presentation: Some(convert::presentation(&e.doc)), revision: e.revision })),
                None => Err(error(ErrorCode::NotFound, format!("no presentation {}", g.id))),
            }
        }
        Some(Body::GetPlaylists(_)) => {
            let (lib, seq) = app.hub.snapshot();
            Ok(R::Playlists(pb::PlaylistList { items: lib.playlist_tree(), seq }))
        }
        Some(Body::EditPresentation(mut e)) if preparation => {
            let (lib, _) = app.hub.snapshot();
            match crate::song::plan_edit(&lib, &mut e) {
                Ok(()) => to_core(app, Command::EditPlanSong(e)).await,
                Err(err) => Err(err),
            }
        }
        Some(Body::EditPresentation(e)) => to_core(app, Command::EditPresentation(e)).await,
        Some(Body::EditPlaylist(e)) => to_core(app, Command::EditPlaylist(e)).await,
        Some(Body::EditTemplate(e)) => to_core(app, Command::EditTemplate(e)).await,
        Some(Body::EditRundown(e)) => to_core(app, Command::EditRundown(e)).await,
        Some(Body::GetDisplayPresets(p)) if !p.history_for.is_empty() => {
            to_core(app, Command::PresetHistory(p.history_for)).await
        }
        Some(Body::GetDisplayPresets(_)) => to_core(app, Command::GetLooks).await.map(display_presets),
        Some(Body::DuplicateDisplayPreset(p)) if local => to_core(app, Command::DuplicateDisplayPreset(p)).await,
        Some(Body::DuplicateDisplayPreset(_)) => Err(error(ErrorCode::Unauthorized, "Create presets on the booth.")),
        Some(Body::EditDisplayPreset(e)) => to_core(app, Command::EditDisplayPreset(Box::new(e))).await,
        Some(Body::RenameDisplayPreset(r)) => {
            let stage = app.hub.snapshot().0.stage_layouts.contains(&r.from);
            let look = to_core(app, Command::RenameLook(pb::RenameLook { from: r.from.clone(), to: r.to.clone() })).await;
            match look {
                Ok(_) if stage => to_core(app, Command::RenameStageLayout(pb::RenameStageLayout { from: r.from, to: r.to })).await,
                other => other,
            }
        }
        Some(Body::RenameLook(r)) => to_core(app, Command::RenameLook(r)).await,
        Some(Body::RenameStageLayout(r)) => to_core(app, Command::RenameStageLayout(r)).await,
        Some(Body::Live(c)) if c.cmd.is_some() => to_core(app, Command::Live(c)).await,
        Some(Body::Live(_)) => Err(error(ErrorCode::BadRequest, "empty live command")),
        Some(Body::GetSetup(_)) => to_core(app, Command::GetSetup { local }).await,
        Some(Body::GetPlanSync(_) | Body::GetBoothAccess(_) | Body::SetBoothAccess(_)) if !local => {
            Err(error(ErrorCode::Unauthorized, "Booth access settings require the local operator"))
        }
        Some(Body::GetPlanSync(_)) => Ok(R::PlanSync(app.booth_access.as_ref()
            .map(|access| access.plan_sync()).unwrap_or_default())),
        Some(Body::GetBoothAccess(_)) => app.booth_access.as_ref()
            .map(|access| R::BoothAccess(access.status()))
            .ok_or_else(|| error(ErrorCode::NotFound, "Booth access is unavailable")),
        Some(Body::SetBoothAccess(change)) => match &app.booth_access {
            Some(access) => {
                let access = Arc::clone(access);
                match tokio::task::spawn_blocking(move || access.update(change)).await {
                    Ok(result) => result.map(R::BoothAccess),
                    Err(_) => Err(error(ErrorCode::Rejected, "Booth settings could not be saved")),
                }
            }
            None => Err(error(ErrorCode::NotFound, "Booth access is unavailable")),
        },
        Some(Body::SetSettings(s)) => to_core(app, Command::SetSettings { settings: s.settings.unwrap_or_default(), local }).await,
        Some(Body::NewToken(_)) => to_core(app, Command::NewToken { local }).await,
        Some(Body::PlayTestTone(_)) => to_core(app, Command::PlayTestTone).await,
        Some(Body::DisconnectLaptop(_)) => to_core(app, Command::DisconnectLaptop).await,
        Some(Body::SetPreviews(p)) => to_core(app, Command::SetPreviews { client, previews: p, local }).await,
        Some(Body::ApplyUpdate(request)) => to_core(app, Command::ApplyUpdate { local, request }).await,
        Some(Body::AllowNdi(_)) => to_core(app, Command::AllowNdi { local }).await,
        Some(Body::CheckForUpdates(_)) => to_core(app, Command::CheckForUpdates { local }).await,
        Some(Body::ListBibles(_)) => Ok(crate::scripture::list(&app.bibles)),
        Some(Body::LookupScripture(l)) => crate::scripture::lookup(&app.bibles, &l),
        Some(Body::SearchScripture(s)) => crate::scripture::search(&app.bibles, &s),
        Some(Body::GetSuggestions(g)) => suggestions(app, &g.presentation_id),
        Some(Body::CheckLyrics(check)) => check_lyrics(app, check).await,
        Some(Body::ProposeSong(p)) => propose_song(app, p).await,
        Some(Body::AskHelp(ask)) => to_core(app, Command::AskHelp { ask, answers: help.clone() }).await,
        Some(Body::Diagnose(d)) => to_core(app, Command::Diagnose(d)).await,
        Some(Body::SearchLibrary(q)) => {
            let index = app.search.clone().lock_owned().await;
            let (lib, _) = app.hub.snapshot();
            tokio::task::spawn_blocking(move || index.search(&lib, &q)).await
                .map(R::LibraryHits)
                .map_err(|_| error(ErrorCode::Rejected, "Library search did not finish."))
        }
        Some(Body::CheckPlaylist(c)) => to_core_within(app, Command::CheckPlaylist(c), CHECK_TIMEOUT).await,
        Some(Body::CheckRundownFiles(c)) => to_core(app, Command::CheckRundownFiles(c)).await,
        Some(Body::ImportDeck(i)) => to_core_within(app, Command::ImportDeck(i, updates), IMPORT_TIMEOUT).await,
        Some(Body::ImportMedia(i)) => to_core_within(app, Command::ImportMedia(i, updates), IMPORT_TIMEOUT).await,
        Some(Body::ListPlanAttachments(_) | Body::ImportPlanAttachment(_) | Body::PublishPlanAttachment(_)) if !local =>
            Err(error(ErrorCode::Unauthorized, "myPlan attachments are available on the booth computer")),
        Some(Body::ListPlanAttachments(card)) => to_core(app, Command::ListPlanAttachments(card)).await,
        Some(Body::ImportPlanAttachment(file)) => to_core_within(app, Command::ImportPlanAttachment(file, updates), IMPORT_TIMEOUT).await,
        Some(Body::PublishPlanAttachment(_)) => Err(error(ErrorCode::Rejected, "Attach files in myPlan.")),
        Some(Body::ListMedia(_)) => to_core_within(app, Command::ListMedia { local }, CHECK_TIMEOUT).await,
        Some(Body::SetMediaCollection(_)) if !local =>
            Err(error(ErrorCode::Unauthorized, "Edit collections on the booth computer")),
        Some(Body::SetMediaCollection(edit)) => to_core_within(app, Command::SetMediaCollection(edit), CHECK_TIMEOUT).await,
        Some(Body::MediaPoster(request)) => to_core_within(app, Command::MediaPoster { request, local }, CHECK_TIMEOUT).await,
        Some(Body::GetDeckPage(request)) if local => to_core_within(app, Command::GetDeckPage(request), IMPORT_TIMEOUT).await,
        Some(Body::GetDeckPage(_)) => Err(error(ErrorCode::Unauthorized, "Open the editor on the booth.")),
        Some(Body::RenderOutput(request)) if local => to_core_within(app, Command::RenderOutput(request), CHECK_TIMEOUT).await,
        Some(Body::RenderOutput(_)) => Err(error(ErrorCode::Unauthorized, "Open the editor on the booth.")),
        Some(Body::RenderBackground(request)) if local => to_core_within(app, Command::RenderBackground(request), CHECK_TIMEOUT).await,
        Some(Body::RenderBackground(_)) => Err(error(ErrorCode::Unauthorized, "Open the editor on the booth.")),
        Some(Body::InspectMusicLink(r)) if engine::model::is_music_link(&r.url) =>
            to_core_within(app, Command::InspectMusicLink(r.url), CHECK_TIMEOUT).await,
        Some(Body::InspectMusicLink(_)) => Err(error(ErrorCode::BadRequest, "Paste a YouTube or YouTube Music link.")),
        Some(Body::FindCameras(_)) if local => to_core(app, Command::FindCameras).await,
        Some(Body::FindCameras(_)) => Err(error(ErrorCode::Unauthorized, "Choose cameras on the booth computer.")),
        Some(Body::FindControllers(r)) if local => to_core(app, Command::FindControllers(r.learn)).await,
        Some(Body::FindControllers(_)) => Err(error(ErrorCode::Unauthorized, "Choose controllers on the booth computer.")),
        Some(Body::FontSamples(r)) if r.fonts.len() <= 32 => to_core_within(app, Command::FontSamples(r), CHECK_TIMEOUT).await,
        Some(Body::FontSamples(_)) => Err(error(ErrorCode::BadRequest, "Ask for at most 32 fonts at a time.")),
        Some(Body::FitSavedLyrics(f)) => fit_saved_lyrics(app, f).await,
        Some(Body::IdentifyDisplays(_)) => to_core(app, Command::IdentifyDisplays { local }).await,
        Some(Body::ImportPropresenter(i)) => to_core_within(app, Command::ImportProPresenter { folder: i.folder, local }, PROPRESENTER_TIMEOUT).await,
        Some(Body::ImportSongs(i)) if local => import_songs(app, i.paths).await,
        Some(Body::ImportBible(i)) if local => {
            let bibles = app.bibles.clone();
            tokio::task::spawn_blocking(move || bibles.import(i)).await
                .unwrap_or_else(|_| Err(error(ErrorCode::Rejected, "Could not read the Bible.")))
                .map(|bibles| pb::response::Result::Bibles(pb::BibleList { bibles }))
        }
        Some(Body::ImportSongs(_) | Body::ImportBible(_)) => Err(error(ErrorCode::Unauthorized, "Import on the booth computer.")),
        Some(Body::RestoreBackup(b)) => to_core_within(app, Command::RestoreBackup { path: b.path, test_library: b.test_library, local }, PROPRESENTER_TIMEOUT).await,
        Some(Body::GetLooks(_)) => to_core(app, Command::GetLooks).await,
        Some(Body::EditLook(e)) => to_core(app, Command::EditLook(e)).await,
        Some(Body::EditBackground(e)) => to_core(app, Command::EditBackground(e)).await,
        Some(Body::EditStageLayout(e)) => to_core(app, Command::EditStageLayout(e)).await,
        Some(Body::GetUsage(_)) => to_core_within(app, Command::GetUsage, CHECK_TIMEOUT).await,
        Some(Body::FitText(f)) => to_core_within(app, Command::FitText(f), CHECK_TIMEOUT).await,
        Some(Body::TestSignal(screen_id)) => to_core_within(app, Command::TestSignal { local, screen_id }, HEALTH_TIMEOUT).await,
        Some(Body::GetHealth(g)) => to_core_within(app, Command::GetHealth { recheck: g.recheck, program_return: g.program_return }, HEALTH_TIMEOUT).await,
        Some(Body::ApplyFixes(fixes)) => to_core_within(app, Command::ApplyFixes { fixes, local }, HEALTH_TIMEOUT).await,
        Some(Body::UndoFix(u)) => to_core_within(app, Command::UndoFix { id: u.id, local }, HEALTH_TIMEOUT).await,
        Some(Body::MakeScripture(m)) => match crate::scripture::make(&app.bibles, &app.hub.snapshot().0, &m) {
            Ok(doc) => {
                let mut presentation = convert::presentation(&doc);
                if m.fit_outputs && m.slide_parts == 0 && m.max_chars == 0 {
                    match to_core_within(app, Command::FitScripture(presentation), CHECK_TIMEOUT).await {
                        Ok(R::Presentation(fit)) => presentation = fit.presentation.unwrap_or_default(),
                        other => return pb::Response { id: req.id, result: Some(other.unwrap_or_else(R::Error)) },
                    }
                }
                if m.preview {
                    return pb::Response { id: req.id, result: Some(R::Presentation(pb::PresentationDoc {
                        presentation: Some(presentation), revision: 0,
                    })) };
                }
                let edit = pb::EditPresentation {
                    id: doc.id.clone(),
                    base_revision: 0,
                    ops: vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::Replace(presentation.clone())) }],
                    ..Default::default()
                };
                match to_core(app, Command::EditPresentation(edit)).await {
                    Ok(pb::response::Result::Done(d)) => Ok(pb::response::Result::Presentation(pb::PresentationDoc { presentation: Some(presentation), revision: d.revision })),
                    other => other,
                }
            }
            Err(e) => Err(e),
        },
    };
    pb::Response { id: req.id, result: Some(result.unwrap_or_else(R::Error)) }
}

/// GetLooks' answer as display presets: each look with the stage layout of its name.
fn display_presets(r: pb::response::Result) -> pb::response::Result {
    let pb::response::Result::Looks(l) = r else { return r };
    let named = |name: &str| l.stage_layouts.iter().find(|s| s.name == name).cloned();
    pb::response::Result::DisplayPresets(pb::DisplayPresetList {
        presets: l.looks.iter().map(|look| pb::DisplayPreset { name: look.name.clone(), stage: named(&look.name), look: Some(look.clone()), own: None }).collect(),
        stage_only: l.stage_layouts.iter().filter(|s| !l.looks.iter().any(|k| k.name == s.name)).cloned().collect(),
        backgrounds: l.backgrounds,
        versions: Vec::new(),
    })
}

/// The held spelling rules and the Bible comparison for one presentation, from the latest snapshot.
fn suggestions(app: &App, id: &str) -> Result<pb::response::Result, pb::Error> {
    let (lib, _) = app.hub.snapshot();
    let entry = lib.presentation(id).ok_or_else(|| error(ErrorCode::NotFound, format!("no presentation {id}")))?;
    let net = app.spelling.borrow().clone().ok_or_else(|| error(ErrorCode::Rejected, "the spelling rules are not loaded"))?;
    let bibles = if engine::spelling::net::needs_bibles(&entry.doc) { app.bibles.scripture() } else { Vec::new() };
    let refs: Vec<&engine::bible::Bible> = bibles.iter().map(|b| b.as_ref()).collect();
    let items = engine::spelling::net::suggestions(&net, &entry.doc, &refs).iter().map(convert::correction).collect();
    Ok(pb::response::Result::Suggestions(pb::Suggestions { presentation_id: id.to_owned(), revision: entry.revision, items }))
}

async fn to_core(app: &App, command: Command) -> Result<pb::response::Result, pb::Error> {
    to_core_within(app, command, CORE_TIMEOUT).await
}

// On a cold start the socket can open before the dictionaries are ready.
// Only an explicit wording request waits. The socket still serves Live.
async fn await_lyric_rules(app: &App) -> Result<(), pb::Error> {
    if app.spelling.borrow().is_some() { return Ok(()); }
    let mut rules = app.spelling.subscribe();
    match tokio::time::timeout(CORE_TIMEOUT, rules.wait_for(Option::is_some)).await {
        Ok(Ok(_)) => Ok(()),
        _ => Err(error(ErrorCode::Rejected, "Lyric rules are unavailable. Try again.")),
    }
}

async fn check_lyrics(app: &App, mut check: pb::CheckLyrics) -> Result<pb::response::Result, pb::Error> {
    if !check.skip_wording { await_lyric_rules(app).await?; }
    let draft = check.draft.take();
    to_core_within(app, Command::ReviewLyrics { check, draft }, Duration::from_secs(31)).await
}

// Reusing a song and previewing slide breaks do not need a wording lookup.
// Use the same review worker to check connectivity without sending any words.
async fn check_lyric_connection(app: &App, presentation_id: String, draft: Option<pb::Presentation>) -> Result<(), pb::Error> {
    check_lyrics(app, pb::CheckLyrics { presentation_id, draft, skip_wording: true, skip_sections: true }).await?;
    Ok(())
}

async fn fit_saved_lyrics(app: &App, request: pb::FitSavedLyrics) -> Result<pb::response::Result, pb::Error> {
    if request.base_revision == 0 {
        check_lyric_connection(app, request.presentation_id.clone(), request.draft.clone()).await?;
    }
    to_core_within(app, Command::FitSavedLyrics(request), CHECK_TIMEOUT).await
}

async fn propose_song(app: &App, mut request: pb::ProposeSong) -> Result<pb::response::Result, pb::Error> {
    use pb::response::Result as R;
    if matches!(request.library.trim(), "" | "Song" | "SING") {
        request.check_references = true;
        await_lyric_rules(app).await?;
    }
    let net = app.spelling.borrow().clone();
    let bibles = app.bibles.scripture_in_memory();
    let refs: Vec<&engine::bible::Bible> = bibles.iter().map(|b| b.as_ref()).collect();
    let (library, _) = app.hub.snapshot();
    let R::SongProposal(mut song) = crate::song::propose(&library, net.as_deref(), &refs, &request)? else {
        return Err(error(ErrorCode::Rejected, "Could not prepare the song."));
    };
    let is_new = song.presentation.as_ref().is_some_and(|draft| library.presentation(&draft.id).is_none());
    let lyrics = song.presentation.as_ref().filter(|d| matches!(d.library.as_str(), "Song" | "SING"));
    if !is_new && let Some(saved) = lyrics
        && let Err(e) = check_lyric_connection(app, saved.id.clone(), None).await
        && !unanswered(&e)
    {
        return Err(e);
    }
    let check = is_new && lyrics.is_some();
    let apply = check && !request.review_only && !song.authored_breaks;
    if apply && let Some(net) = net.as_deref() {
        let review = review_new_song(app, song.presentation.clone()).await?;
        crate::song::apply_reference_review(&mut song, review, net);
    }
    if is_new && request.auto_reflow && !song.authored_breaks {
        let answer = to_core_within(app, Command::ReflowSong(song), CHECK_TIMEOUT).await?;
        let R::SongProposal(fitted) = answer else { return Ok(answer) };
        song = fitted;
    }
    if check && song.review.is_none() {
        song.review = Some(review_new_song(app, song.presentation.clone()).await?);
    }
    if check && let Some(draft) = &mut song.presentation {
        draft.lyrics_unchecked = song.review.as_ref()
            .is_some_and(|r| r.status() == pb::LyricReferenceStatus::Unavailable);
    }
    Ok(R::SongProposal(song))
}

/// Songs from other programs. Their wording stays as it is, and long lines break where the screens need it.
async fn import_songs(app: &App, paths: Vec<String>) -> Result<pb::response::Result, pb::Error> {
    let (library, _) = app.hub.snapshot();
    if paths.is_empty() {
        let sources = tokio::task::spawn_blocking(move || crate::song::sources(&library)).await.unwrap_or_default();
        return Ok(pb::response::Result::ImportReport(pb::ImportReport { sources, ..Default::default() }));
    }
    let (songs, mut report) = tokio::task::spawn_blocking(move || crate::song::import(&library, &paths)).await
        .map_err(|_| error(ErrorCode::Rejected, "Could not read the songs."))?;
    // The library is backed up before the first part. Each part goes to the core at once: a large collection
    // shows its progress, and a video on the screens keeps moving.
    for (at, part) in songs.chunks(48).enumerate() {
        let waiting: Vec<_> = part.iter().map(|song| {
            let (app, song) = (app.clone(), song.clone());
            tokio::spawn(async move { to_core_within(&app, Command::ReflowSong(song), CHECK_TIMEOUT).await })
        }).collect();
        let mut fitted = Vec::with_capacity(part.len());
        for (song, answer) in part.iter().zip(waiting) {
            let done = match answer.await {
                Ok(Ok(pb::response::Result::SongProposal(s))) => s.presentation,
                _ => None,
            };
            fitted.extend(done.or_else(|| song.presentation.clone()));
        }
        report.presentations += fitted.len() as u32;
        to_core_within(app, Command::AddSongs { songs: fitted, first: at == 0 }, PROPRESENTER_TIMEOUT).await?;
    }
    Ok(pb::response::Result::ImportReport(report))
}

/// The online check did not answer. A busy checker or rules that still load stay errors.
fn unanswered(e: &pb::Error) -> bool {
    [crate::LYRICS_OFFLINE, crate::LYRICS_UNAVAILABLE].contains(&e.message.as_str())
}

/// A service goes on without internet (owner, 17 Dec 2026): the song is prepared here and marked as not checked.
async fn review_new_song(app: &App, draft: Option<pb::Presentation>) -> Result<pb::LyricReview, pb::Error> {
    let command = Command::ReviewLyrics { check: pb::CheckLyrics::default(), draft };
    match to_core_within(app, command, Duration::from_secs(31)).await {
        Ok(pb::response::Result::LyricReview(review)) => Ok(review),
        Ok(_) => Err(error(ErrorCode::Rejected, "Could not check the song.")),
        Err(e) if unanswered(&e) => Ok(pb::LyricReview {
            status: pb::LyricReferenceStatus::Unavailable.into(), ..Default::default()
        }),
        Err(e) => Err(e),
    }
}

async fn to_core_within(app: &App, command: Command, timeout: Duration) -> Result<pb::response::Result, pb::Error> {
    let (reply, answer) = oneshot::channel();
    app.core.submit(command, reply);
    match tokio::time::timeout(timeout, answer).await {
        Ok(Ok(Ok(answer))) => Ok(answer),
        Ok(Ok(Err(e))) => Err(e),
        _ => Err(error(ErrorCode::CoreUnavailable, "the core did not answer")),
    }
}

#[test]
fn telemetry_packets_share_only_the_unmodified_state() {
    let state = pb::Telemetry {
        frame: 123,
        deck_navigation: Some(pb::DeckNavigation { token: "page".into(), ..Default::default() }),
        ..Default::default()
    };
    let frame = TelemetryFrame::new(state.clone());
    for format in [Format::Binary, Format::Json] {
        let plain = encode(format, Msg::Telemetry(state.clone()));
        let expected = |connected, waiting| {
            let mut t = state.clone();
            let nav = t.deck_navigation.as_mut().unwrap();
            nav.phone_connected = connected;
            nav.phone_waiting = waiting;
            encode(format, Msg::Telemetry(t))
        };
        assert_eq!(frame.packet(format, Some(phone::StateCode::Waiting), false), expected(false, true));
        let first = frame.packet(format, None, false);
        assert_eq!(first, plain);
        assert_eq!(frame.packet(format, Some(phone::StateCode::Connected), false), expected(true, false));
        assert_eq!(frame.packet(format, None, true), expected(true, false));
        assert_eq!(frame.packet(format, Some(phone::StateCode::Waiting), true), expected(true, true));
        let last = frame.packet(format, None, false);
        assert_eq!(last, plain);
        assert_eq!(first.into_data().as_ptr(), last.into_data().as_ptr());
    }
}
