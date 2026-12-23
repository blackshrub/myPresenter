//! Slide control via the booth gateway or LAN. A phone never receives the API
//! credential, deck token, library, screen previews, or a general Live route.
use super::*;
use axum::{response::Html, routing::get};
use sha2::{Digest, Sha256};
use std::net::{IpAddr, SocketAddr, UdpSocket};
use tokio::{
    sync::watch,
    time::{Instant, timeout},
};

#[derive(Clone, Copy, PartialEq)]
pub(super) enum StateCode {
    Off,
    Waiting,
    Connected,
}

pub(super) struct Phone {
    token: String,
    status: watch::Sender<StateCode>,
    task: tokio::task::JoinHandle<()>,
    _slot: tokio::sync::OwnedSemaphorePermit,
}

impl Drop for Phone {
    fn drop(&mut self) {
        self.status.send_replace(StateCode::Off);
        self.task.abort();
    }
}

enum Link {
    Lan(WebSocket),
    Web(mpsc::Receiver<String>, mpsc::Sender<String>),
}

impl Link {
    async fn recv(&mut self) -> Option<Message> {
        match self {
            Self::Lan(ws) => ws.recv().await?.ok(),
            Self::Web(input, _) => match input.recv().await? {
                s if s == "pong" => Some(Message::Pong(Default::default())),
                s => Some(Message::Text(s.into())),
            },
        }
    }

    async fn send(&mut self, frame: Message) -> Result<(), ()> {
        match self {
            Self::Lan(ws) => ws.send(frame).await.map_err(|_| ()),
            Self::Web(_, output) => output
                .try_send(match frame {
                    Message::Text(t) => t.to_string(),
                    Message::Ping(_) => "ping".into(),
                    _ => return Err(()),
                })
                .map_err(|_| ()),
        }
    }
}

#[derive(Clone)]
struct Session {
    app: App,
    token: String,
    origin: String,
    persistent: bool,
    secret: String,
    pictures: watch::Sender<Option<crate::PhoneView>>,
    status: watch::Sender<StateCode>,
}

impl Session {
    fn current(&self) -> Option<Arc<TelemetryFrame>> {
        let t = self.app.hub.watch_telemetry().borrow().clone()?;
        let nav = t.deck_navigation.as_ref()?;
        (nav.token == self.token && t.slide.is_some()).then_some(t)
    }

    async fn connect(&self, mut socket: Link) {
        let hello = match socket {
            Link::Web(..) => socket.recv().await,
            Link::Lan(_) => timeout(Duration::from_secs(4), socket.recv())
                .await
                .ok()
                .flatten(),
        };
        let Some(Message::Text(secret)) = hello else {
            return;
        };
        // Only a booth-authenticated gateway can resolve the short URL.
        // Local sockets always require the random key in the QR fragment.
        if !(secret.as_str() == self.secret
            || (matches!(socket, Link::Web(..)) && secret == "join"))
            || self.current().is_none()
        {
            return;
        }
        if !self.status.send_if_modified(|s| {
            if *s != StateCode::Waiting {
                return false;
            }
            *s = StateCode::Connected;
            true
        }) {
            return;
        }
        let mut stop = self.status.subscribe();
        tokio::select! {
            _ = stop.changed() => (),
            _ = self.drive(&mut socket) => (),
            _ = tokio::time::sleep(Duration::from_secs(3 * 3600)), if !self.persistent => (),
        }
        self.status.send_replace(StateCode::Off);
    }

    fn album(&self, t: &pb::Telemetry) -> Option<Arc<crate::PhoneAlbum>> {
        let (lib, _) = self.app.hub.snapshot();
        let deck = lib.presentation(&t.presentation_id)?;
        if Some(deck.revision) != t.on_air_revision {
            return None;
        }
        let album = self.app.booth_access.as_ref()?.phone_album(&deck.doc, t)?;
        (album.labels.len() == t.slides as usize).then(|| Arc::new(album))
    }

    async fn drive(&self, socket: &mut Link) {
        let mut telemetry = self.app.hub.watch_telemetry();
        let mut heartbeat = tokio::time::interval(Duration::from_secs(5));
        let mut seen = Instant::now();
        let mut last = None;
        let mut timer = None;
        // A persistent public address can outlive a pairing. A late command
        // from the previous speaker must not match a new session's first page.
        let mut seed = [0; 8];
        if matches!(socket, Link::Web(..)) && getrandom::fill(&mut seed).is_err() {
            return;
        }
        let mut sequence = u64::from_le_bytes(seed) & ((1 << 51) - 1);
        let mut album = None;
        let mut revision = None;
        let mut submitted = 0_u64;
        let mut last_command = None::<Instant>;
        loop {
            if *self.status.borrow() != StateCode::Connected {
                break;
            }
            let Some(t) = self.current() else { break };
            let Some(nav) = &t.deck_navigation else { break };
            let Some(index) = t.slide else { break };
            // Source page numbers can run backwards after a local reorder.
            // Only the booth knows whether the next action starts another card.
            let handoff = nav.next.is_none() && t.segment.as_ref().is_some_and(|s| !s.next_item_id.is_empty());
            let position = (
                index,
                handoff,
                nav.previous,
                nav.next,
                nav.page,
                nav.pages,
                t.slides,
                t.on_air_revision,
                t.cue_preview.as_ref().map(|p| (p.position, p.revision)),
            );
            if last != Some(position) {
                last = Some(position);
                sequence += 1;
                let (page, pages) = if nav.pages > 0 {
                    (nav.page, nav.pages)
                } else {
                    (index + 1, t.slides)
                };
                let mut message = serde_json::json!({"page":page,"pages":pages,"seq":sequence,
                    "prev":nav.previous.is_some(),"next":nav.next.is_some()});
                if nav.next.is_none() {
                    message["handoff"] = serde_json::json!(handoff);
                }
                if revision != t.on_air_revision {
                    revision = t.on_air_revision;
                    album = self.album(&t);
                }
                // Use the actual step, including builds within the same Canva page.
                let view = album.as_ref().and_then(|set| {
                    let current = index as usize;
                    let label = set.labels.get(current)?;
                    if label.split('.').next()?.parse::<u32>().ok()? != page {
                        return None;
                    }
                    let next = nav.next.map(|n| n as usize);
                    message["album"] = serde_json::json!(set.id);
                    message["labels"] = serde_json::json!(set.labels.join(" "));
                    message["step"] = serde_json::json!(current);
                    message["after"] = serde_json::json!(next);
                    Some(crate::PhoneView {
                        album: set.clone(),
                        current,
                        next,
                    })
                });
                self.pictures.send_replace(view);
                if socket
                    .send(Message::Text(message.to_string().into()))
                    .await
                    .is_err()
                {
                    break;
                }
            }
            // Display the booth clock only when it changes. A timer tick can
            // never acknowledge a step, and the phone cannot set this clock.
            let remaining = t
                .stage_timer
                .map(|s| (s.remaining.ceil() as i64, s.running));
            if remaining != timer {
                timer = remaining;
                let update = serde_json::json!({"timer":timer});
                if socket
                    .send(Message::Text(update.to_string().into()))
                    .await
                    .is_err()
                {
                    break;
                }
            }
            tokio::select! {
                biased;
                _ = telemetry.changed() => continue,
                _ = heartbeat.tick() => {
                    if seen.elapsed().as_secs() > 16 || socket.send(Message::Ping(Default::default())).await.is_err() { break; }
                }
                frame = socket.recv() => {
                    let text = match frame {
                        Some(Message::Pong(_)) => { seen = Instant::now(); continue; }
                        Some(Message::Text(s)) => s,
                        _ => break,
                    };
                    let Some((direction, seq)) = text.split_once(' ') else { break };
                    let previous = match direction { "prev" => true, "next" => false, _ => break };
                    if submitted == sequence || seq.parse::<u64>().ok() != Some(sequence) || (if previous { nav.previous } else { nav.next }).is_none() { continue; }
                    if last_command.is_some_and(|at| at.elapsed().as_millis() < 180) {
                        // Re-enable the controls at the confirmed position after a bounce.
                        last = None;
                        continue;
                    }
                    if *self.status.borrow() != StateCode::Connected { break; }
                    submitted = sequence;
                    last_command = Some(Instant::now());
                    let step = pb::DeckStep { token:self.token.clone(), from_slide:index, previous };
                    let expected = t.cue_preview.as_ref().map(|p| {
                        let mut target = pb::RundownTarget {
                            from_position: Some(p.position), ..Default::default()
                        };
                        if p.revision != 0 {
                            target.rundown_id = t.rundown.clone().unwrap_or_default();
                            target.revision = p.revision;
                            target.run = t.progress.as_ref().map_or(1, |s| s.run);
                        }
                        target
                    });
                    let cmd = pb::LiveCommand { cmd: Some(pb::live_command::Cmd::DeckStep(step)), expected };
                    if to_core_within(&self.app, Command::Live(cmd), Duration::from_secs(1)).await.is_err() { break; }
                }
            }
        }
    }
}

async fn thumbnail(
    State(session): State<Session>,
    axum::extract::Path((album, index)): axum::extract::Path<(String, usize)>,
) -> Result<impl IntoResponse, StatusCode> {
    let active = || {
        let t = session.current()?;
        let view = session.pictures.borrow().clone()?;
        (*session.status.borrow() == StateCode::Connected
            && view.album.id == album
            && t.slide == Some(view.current as u32))
        .then_some(view)
    };
    let view = active().ok_or(StatusCode::NOT_FOUND)?;
    let image = view.thumbnail(index).await.ok_or(StatusCode::NOT_FOUND)?;
    active().ok_or(StatusCode::NOT_FOUND)?;
    Ok((
        [
            (header::CONTENT_TYPE, "image/jpeg"),
            (header::CACHE_CONTROL, "private, max-age=600, immutable"),
        ],
        image,
    ))
}

async fn upgrade_phone(
    State(session): State<Session>,
    headers: HeaderMap,
    ws: WebSocketUpgrade,
) -> axum::response::Response {
    if headers.get(header::ORIGIN).and_then(|v| v.to_str().ok()) != Some(&session.origin)
        || *session.status.borrow() != StateCode::Waiting
    {
        return StatusCode::FORBIDDEN.into_response();
    }
    ws.max_message_size(128)
        .max_frame_size(128)
        .on_upgrade(move |socket| async move { session.connect(Link::Lan(socket)).await })
}

fn private_address() -> Option<IpAddr> {
    // A UDP connect selects the route without sending a datagram.
    let route = UdpSocket::bind("0.0.0.0:0").ok()?;
    route.connect("192.0.2.1:80").ok()?;
    let IpAddr::V4(ip) = route.local_addr().ok()?.ip() else {
        return None;
    };
    ip.is_private().then_some(IpAddr::V4(ip))
}

impl Phone {
    pub(super) fn matches(&self, token: &str) -> bool {
        self.token == token
    }

    pub(super) async fn pair(
        app: &App,
        token: String,
        ip: Option<IpAddr>,
        local_only: bool,
        presentation: Option<String>,
    ) -> Option<(Self, watch::Receiver<StateCode>, String)> {
        // Only one live deck can accept commands, even with multiple phones or operators.
        let slot = if local_only {
            // A handoff to the direct LAN socket releases the old relay first.
            timeout(
                Duration::from_millis(400),
                app.phone_slot.clone().acquire_owned(),
            )
            .await
            .ok()?
            .ok()?
        } else {
            app.phone_slot.clone().try_acquire_owned().ok()?
        };
        let secret = crate::new_token();
        let (incoming, input) = mpsc::channel(8);
        let (output, outgoing) = mpsc::channel(8);
        let persistent = presentation.is_some();
        let (pictures, receiver) = watch::channel(None);
        let relay = if local_only {
            None
        } else {
            app.booth_access.as_ref().and_then(|access| {
                let card = presentation.as_ref().and_then(|id| {
                    let live = app.hub.watch_telemetry().borrow().clone()?;
                    if live.presentation_id != *id || live.deck_navigation.as_ref()?.token != token { return None; }
                    live_card(app, &live)
                });
                access.route_phone(crate::PhoneRelay {
                    card,
                    presentation,
                    digest: format!("{:x}", Sha256::digest(secret.as_bytes())),
                    incoming,
                    outgoing,
                    pictures: receiver,
                })
            })
        };
        let (listener, origin) = if let Some(url) = relay {
            (None, url)
        } else {
            let listener = tokio::net::TcpListener::bind(SocketAddr::new(ip?, 0))
                .await
                .ok()?;
            let url = format!("http://{}", listener.local_addr().ok()?);
            (Some(listener), url)
        };
        let address = if persistent {
            origin.clone()
        } else if listener.is_some() {
            format!("{origin}/#{secret}")
        } else {
            format!("{origin}#{secret}")
        };
        let (status, pending) = watch::channel(StateCode::Waiting);
        let session = Session {
            app: app.clone(),
            token: token.clone(),
            origin,
            persistent,
            secret,
            pictures,
            status: status.clone(),
        };
        // A one-slide card still shows the current slide and Stage timer.
        session.current()?;
        let router = axum::Router::new()
            .route("/", get(|| async {
                ([(header::CACHE_CONTROL, "no-store"), (header::REFERRER_POLICY,"no-referrer"),
                    (header::CONTENT_SECURITY_POLICY, "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'")],
                    Html(include_str!("../../../gateway/phone.html")))
            }))
            .route("/remote/slides/{album}/{index}", get(thumbnail))
            .route("/step", get(upgrade_phone)).with_state(session.clone());
        let task = tokio::spawn(async move {
            let mut telemetry = session.app.hub.watch_telemetry();
            let mut subscribed = session.status.subscribe();
            let until = async {
                let expiry = Instant::now() + Duration::from_secs(120);
                while session.current().is_some() {
                    let phase = *subscribed.borrow_and_update();
                    if phase == StateCode::Off {
                        break;
                    }
                    tokio::select! {
                        _ = subscribed.changed() => (),
                        _ = telemetry.changed() => (),
                        _ = tokio::time::sleep_until(expiry), if !persistent && phase == StateCode::Waiting => break,
                    }
                }
            };
            tokio::select! {
                _ = async {
                    if let Some(listener) = listener {
                        let _ = axum::serve(listener, router).await;
                    } else {
                        session.connect(Link::Web(input, output)).await;
                    }
                } => (),
                _ = until => (),
            }
            session.status.send_replace(StateCode::Off);
        });
        Some((
            Self {
                token,
                status,
                task,
                _slot: slot,
            },
            pending,
            address,
        ))
    }
}

/// A repeated use of the same file is a different invitation. Split ranges
/// around a video keep the invitation of their original presentation card.
fn live_card(app: &App, live: &pb::Telemetry) -> Option<(String, String)> {
    let doc = live.rundown.as_ref()?;
    let on_air = live.segment.as_ref()?;
    if on_air.rundown_id != *doc { return None; }
    let current = &live.progress.as_ref()?.item_id;
    let (lib, _) = app.hub.snapshot();
    let (segment, items) = lib.segment_for_item(doc, current)?;
    if segment.id != on_air.segment_id { return None; }
    let item = *items.iter().find(|item| item.id == *current)?;
    Some((doc.clone(), invitation_item(&items, item, &live.presentation_id)?.to_owned()))
}

fn invitation_item<'a>(
    items: &[&'a engine::model::Item], item: &'a engine::model::Item, id: &str,
) -> Option<&'a str> {
    let matches = |i: &engine::model::Item| matches!(&i.kind,
        engine::model::PlaylistItem::Presentation { presentation_id: Some(p), .. } if p == id);
    if !matches(item) { return None; }
    let root = if item.plan.sequence_id.is_empty() { item } else {
        items.iter().copied().find(|i| i.plan.sequence_id == item.plan.sequence_id && matches(i))?
    };
    Some(&root.id)
}

/// Persistent presentation links follow the live card, independent of any one
/// operator window. This task never holds a grant to the general API.
pub(crate) struct Supervisor {
    pub(super) connected: watch::Sender<Option<String>>,
    muted: watch::Sender<Option<String>>,
}
impl Default for Supervisor {
    fn default() -> Self {
        Self {
            connected: watch::channel(None).0,
            muted: watch::channel(None).0,
        }
    }
}

pub(super) async fn follow(app: App) {
    let mut muted = app.canva_phone.muted.subscribe();
    let mut active: Option<Phone> = None;
    let mut status = watch::channel(StateCode::Off).1;
    let mut check = tokio::time::interval(Duration::from_millis(250));
    loop {
        tokio::select! {
            _ = muted.changed() => (),
            _ = check.tick() => (),
            _ = status.changed(), if active.is_some() => (),
        }
        let live = app.hub.watch_telemetry().borrow().clone();
        let target = live.as_ref().and_then(|t| {
            let nav = t.deck_navigation.as_ref()?;
            (muted.borrow().as_ref() != Some(&nav.token))
            .then_some((&nav.token, &t.presentation_id))
        });
        if active.as_ref().is_some_and(|p| {
            *status.borrow() == StateCode::Off || target.is_none_or(|(token, _)| !p.matches(token))
        }) {
            active = None;
        }
        if active.is_none()
            && let Some((token, id)) = target
            && app
                .booth_access
                .as_ref()
                .and_then(|a| a.deck_address(id).or_else(|| {
                    a.speaker_address(&live_card(&app, live.as_ref()?)?)
                }))
                .is_some()
            && let Some((owner, updates, _)) =
                Phone::pair(&app, token.clone(), None, false, Some(id.clone())).await
        {
            active = Some(owner);
            status = updates;
        }
        let token = active
            .as_ref()
            .filter(|_| *status.borrow() == StateCode::Connected)
            .map(|p| p.token.clone());
        app.canva_phone.connected.send_if_modified(|s| {
            if *s == token {
                return false;
            }
            *s = token;
            true
        });
    }
}

// Register a file deck only when the operator asks for a link. A song,
// the next card, or an arbitrary ID must never become a speaker remote.
async fn address(app: &App, id: &str) -> Option<String> {
    let access = app.booth_access.as_ref()?;
    let (lib, _) = app.hub.snapshot();
    let doc = lib.presentation(id)?.doc.clone();
    if doc.library != "PPT" { return None; }
    if let Some(t) = app.hub.watch_telemetry().borrow().as_ref()
        && t.presentation_id == id && t.deck_navigation.is_some()
        && let Some(card) = live_card(app, t)
        && let Some(url) = access.speaker_address(&card) {
        return Some(url);
    }
    if let Some(url) = access.deck_address(id) { return Some(url); }
    if !access.status().connected { return None; }
    let worker = access.clone();
    if !tokio::task::spawn_blocking(move || worker.share_deck(&doc)).await.ok()? {
        return None;
    }
    for _ in 0..15 {
        tokio::time::sleep(Duration::from_millis(70)).await;
        if let Some(url) = access.deck_address(id) { return Some(url); }
    }
    None
}

pub(super) async fn handle(
    app: &App,
    request: &pb::DeckPhone,
    phone: &mut Option<Phone>,
    state: &mut watch::Receiver<StateCode>,
) -> pb::response::Result {
    use pb::response::Result as R;
    if !request.presentation_id.is_empty() {
        return match address(app, &request.presentation_id).await {
            Some(id) => R::Done(pb::Done { id, ..Default::default() }),
            None => R::Error(error(
                ErrorCode::Rejected,
                "The booth gateway is not ready.",
            )),
        };
    }
    let ip = private_address();
    if request.local_only && !request.stop && ip.is_none() {
        // Do not mute an existing public remote if LAN pairing cannot start.
        return R::Error(error(
            ErrorCode::Rejected,
            "No private network is available.",
        ));
    }
    let live = app.hub.watch_telemetry().borrow().clone();
    if let Some(t) = live.as_ref().filter(|t| {
        t.deck_navigation
            .as_ref()
            .is_some_and(|n| n.token == request.token)
    }) {
        if request.stop || request.local_only {
            app.canva_phone
                .muted
                .send_replace(Some(request.token.clone()));
        } else if let Some(address) = address(app, &t.presentation_id).await {
            if app.hub.watch_telemetry().borrow().as_ref()
                .and_then(|t| t.deck_navigation.as_ref()).is_none_or(|n| n.token != request.token) {
                return R::Error(error(ErrorCode::Rejected, "The slide changed."));
            }
            app.canva_phone.muted.send_replace(None);
            return R::Done(pb::Done {
                id: address,
                ..Default::default()
            });
        }
    }
    if request.stop {
        if phone.as_ref().is_some_and(|p| p.matches(&request.token)) {
            *phone = None;
        }
        return crate::done(0);
    }
    if *state.borrow() == StateCode::Off || request.local_only {
        *phone = None;
    }
    // Never issue a temporary public address for a persistent presentation.
    match Phone::pair(
        app,
        request.token.clone(),
        ip,
        true,
        None,
    )
    .await
    {
        Some((new, mut updates, id)) => {
            *phone = Some(new);
            updates.mark_changed();
            *state = updates;
            R::Done(pb::Done { id, ..Default::default() })
        }
        None => R::Error(error(
            ErrorCode::Rejected,
            "Check the connection and select the live deck.",
        )),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use futures_util::StreamExt;
    use tokio_tungstenite::{
        connect_async,
        tungstenite::{Message as Packet, client::IntoClientRequest},
    };

    #[test]
    fn speaker_link_follows_the_continuation_but_not_another_use_of_the_same_file() {
        use engine::model::{Item, PlanItemDetails, PlaylistItem};
        let part = |id: &str, sequence: &str| Item {
            id: id.into(), operator_note: String::new(),
            plan: PlanItemDetails { sequence_id: sequence.into(), ..Default::default() },
            kind: PlaylistItem::Presentation {
                name: "Talk".into(), presentation_id: Some("file".into()), path: String::new(),
                arrangement: None, group_order: Vec::new(), background_path: None, display_preset_id: None,
                display_override: None, slide_range: None, timing: None,
            },
        };
        let mut clip = part("video", "split");
        clip.kind = PlaylistItem::Cue { name: "Pause".into() };
        let parts = [part("earlier", ""), part("talk", "split"), clip, part("part2", "split")];
        let items = parts.each_ref();
        assert_eq!(invitation_item(&items, items[0], "file"), Some("earlier"));
        assert_eq!(invitation_item(&items, items[1], "file"), Some("talk"));
        assert_eq!(invitation_item(&items, items[2], "file"), None);
        assert_eq!(invitation_item(&items, items[3], "file"), Some("talk"));
        assert_eq!(invitation_item(&items, items[3], "other"), None);
    }

    #[tokio::test]
    async fn phone_can_only_step_the_paired_slide_once_and_stops_on_handoff() {
        let (tx, rx) = std::sync::mpsc::channel();
        let app = App {
            hub: Arc::new(Hub::new(Library::default())),
            core: Arc::new(tx),
            token: Arc::new(crate::TokenState {
                token: Default::default(),
                epoch: watch::channel(0).0,
            }),
            trust_loopback: true,
            spelling: watch::channel(None).0,
            bibles: Arc::default(),
            search: Arc::default(),
            moved: Arc::new(watch::channel(String::new()).0),
            phone_slot: Arc::new(tokio::sync::Semaphore::new(1)),
            canva_phone: Default::default(),
            booth_access: None,
        };
        let publish = |token: &str| {
            app.hub.telemetry(pb::Telemetry {
                slide: Some(1),
                slides: 3,
                deck_navigation: Some(pb::DeckNavigation {
                    token: token.into(),
                    previous: Some(0),
                    next: Some(2),
                    page: 1,
                    pages: 2,
                    ..Default::default()
                }),
                ..Default::default()
            })
        };
        let ip = IpAddr::from([127, 0, 0, 1]);
        app.hub.telemetry(pb::Telemetry {
            slide: Some(0), slides: 1,
            deck_navigation: Some(pb::DeckNavigation { token: "one".into(), ..Default::default() }),
            ..Default::default()
        });
        let single = Phone::pair(&app, "one".into(), Some(ip), false, None).await.unwrap();
        drop(single);
        publish("first");
        assert!(
            Phone::pair(&app, "other".into(), Some(ip), false, None)
                .await
                .is_none()
        );
        let (_owner, mut status, url) = Phone::pair(&app, "first".into(), Some(ip), false, None)
            .await
            .unwrap();
        assert!(
            Phone::pair(&app, "first".into(), Some(ip), false, None)
                .await
                .is_none()
        );
        let (origin, secret) = url.split_once("/#").unwrap();
        let endpoint = origin.replace("http://", "ws://") + "/step";
        assert!(connect_async(endpoint.as_str()).await.is_err());
        let connect = || {
            let mut request = endpoint.as_str().into_client_request().unwrap();
            request
                .headers_mut()
                .insert(header::ORIGIN, origin.parse().unwrap());
            connect_async(request)
        };
        let (mut bad, _) = connect().await.unwrap();
        bad.send(Packet::text("not the secret")).await.unwrap();
        assert!(!matches!(
            timeout(Duration::from_secs(2), bad.next()).await.unwrap(),
            Some(Ok(Packet::Text(_)))
        ));
        let (mut socket, _) = connect().await.unwrap();
        socket.send(Packet::text(secret)).await.unwrap();
        let msg = timeout(Duration::from_secs(2), socket.next())
            .await
            .unwrap()
            .unwrap()
            .unwrap();
        let state: serde_json::Value = serde_json::from_str(msg.to_text().unwrap()).unwrap();
        assert_eq!(
            state,
            serde_json::json!({"page":1,"pages":2,"prev":true,"next":true,"seq":1})
        );
        assert!(connect().await.is_err());
        for command in ["next 0", "next 1", "next 1"] {
            socket.send(Packet::text(command)).await.unwrap();
        }
        let (command, reply) = timeout(Duration::from_secs(2), async {
            loop {
                if let Ok(command) = rx.try_recv() {
                    break command;
                }
                tokio::task::yield_now().await;
            }
        })
        .await
        .unwrap();
        let Command::Live(pb::LiveCommand {
            cmd: Some(pb::live_command::Cmd::DeckStep(step)),
            ..
        }) = command
        else {
            panic!()
        };
        assert_eq!(
            step,
            pb::DeckStep {
                token: "first".into(),
                from_slide: 1,
                previous: false
            }
        );
        reply.send(Ok(crate::done(0))).unwrap();
        tokio::time::sleep(Duration::from_millis(240)).await;
        assert!(rx.try_recv().is_err(), "replayed step");
        // A moved final page may precede an inserted video. Do not expose
        // internal rundown IDs to the phone or infer the handoff from page 15.
        for (page, next_item, handoff) in [(15, "private-video-id", true), (3, "", false)] {
            app.hub.telemetry(pb::Telemetry {
                slide: Some(2), slides: 3,
                segment: Some(pb::SegmentState { next_item_id: next_item.into(), ..Default::default() }),
                deck_navigation: Some(pb::DeckNavigation {
                    token: "first".into(), previous: Some(1), page, pages: 15, ..Default::default()
                }),
                ..Default::default()
            });
            let packet = timeout(Duration::from_secs(2), async {
                loop {
                    let frame = socket.next().await.unwrap().unwrap();
                    if frame.is_text() { break frame; }
                    assert!(frame.is_ping());
                }
            }).await.unwrap();
            let text = packet.to_text().unwrap();
            assert!(!text.contains("private-video-id"));
            let update: serde_json::Value = serde_json::from_str(text).unwrap();
            assert_eq!(update["handoff"], handoff);
            assert_eq!(update["next"], false);
        }
        publish("other");
        timeout(
            Duration::from_secs(2),
            status.wait_for(|s| *s == StateCode::Off),
        )
        .await
        .unwrap()
        .unwrap();
    }
}
