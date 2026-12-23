//! The API's promises, end to end over real sockets with a mock core.

use api::pb::{self, server_message::Msg};
use api::{Api, Command, Config, Core, Library, Reply};
use engine::model as m;
use futures_util::{SinkExt, StreamExt};
use prost::Message as _;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;
use tokio_tungstenite::tungstenite::Message;

/// Applies edits the way the real core does (through Api::apply_edit); live commands become events.
struct Mock {
    library: Mutex<Library>,
    api: OnceLock<Api>,
}

impl Core for Mock {
    fn submit(&self, command: Command, reply: Reply) {
        if let Command::ReviewLyrics { draft, .. } = &command {
            // the review worker: an answer, or its refusal without internet
            let offline = draft.as_ref().is_some_and(|d| d.name == "Offline");
            let _ = reply.send(if offline {
                Err(api::library::error(pb::ErrorCode::Rejected, api::LYRICS_OFFLINE))
            } else {
                Ok(pb::response::Result::LyricReview(pb::LyricReview {
                    status: pb::LyricReferenceStatus::NoMatch.into(), ..Default::default()
                }))
            });
            return;
        }
        let api = self.api.get().unwrap();
        let mut lib = self.library.lock().unwrap();
        let result = match api.apply_edit(&mut lib, &command) {
            Some(r) => r,
            None => {
                if let Command::Live(pb::LiveCommand { cmd: Some(pb::live_command::Cmd::GoSlide(g)), .. }) = command {
                    api.live(pb::live_event::Kind::SlideChanged(g));
                }
                Ok(pb::Done::default())
            }
        };
        let _ = reply.send(result.map(pb::response::Result::Done));
    }
}

fn text_slide(id: &str, text: &str) -> m::Slide {
    m::Slide { id: id.into(), enabled: true, size: [1920.0, 1080.0], elements: vec![m::Element::Text(m::TextBox { text: text.into(), ..Default::default() })], ..Default::default() }
}

#[test]
fn lyric_slides_save_in_pairs_and_mismatched_edits_are_atomic() {
    use pb::presentation_op::Op;
    let mut library = Library::from_model(&m::Library::default());
    let mut page = text_slide("a", "Morning\nNight");
    page.lyric_languages = Some(Box::new(m::LyricLanguages {
        source: "en".into(), primary: "id".into(), pairs_per_slide: 2,
        translations: vec![m::LyricTranslation { language: "id".into(), text: "Pagi\nMalam".into() }],
        ..Default::default()
    }));
    let mut p = api::convert::presentation(&m::Presentation {
        id: "song".into(), library: "Song".into(),
        groups: vec![m::Group { id: "g".into(), slides: vec![page], ..Default::default() }], ..Default::default()
    });
    let edit = |base_revision, op| pb::EditPresentation {
        id: "song".into(), base_revision, ops: vec![pb::PresentationOp { op: Some(op) }], ..Default::default()
    };
    let (_, rev) = library.apply_presentation(&edit(0, Op::Replace(p.clone()))).unwrap();
    let unpaired = Op::SetSlideText(pb::SlideText { slide_id: "a".into(), element: 0, text: "Unpaired".into() });
    assert_eq!(library.apply_presentation(&edit(rev, unpaired)).unwrap_err().code(), pb::ErrorCode::Rejected);
    let pair = p.groups[0].slides[0].lyric_languages.as_mut().unwrap();
    pair.primary = "en".into();
    pair.pairs_per_slide = 1;
    assert_eq!(library.apply_presentation(&edit(rev, Op::Replace(p.clone()))).unwrap_err().code(), pb::ErrorCode::Rejected);
    p.groups[0].slides[0].lyric_languages.as_mut().unwrap().pairs_per_slide = 2;
    assert_eq!(library.apply_presentation(&edit(rev, Op::Replace(p))).unwrap().1, rev + 1);
}

fn start(send_buffer: u32) -> (Api, api::Server) {
    start_with(Config { addr: "127.0.0.1:0".parse().unwrap(), send_buffer, ..Default::default() })
}

fn start_with(config: Config) -> (Api, api::Server) {
    start_with_library(config, "Song")
}

fn start_with_library(config: Config, library: &str) -> (Api, api::Server) {
    start_with_song(config, library, false)
}

fn start_with_song(config: Config, library: &str, verified: bool) -> (Api, api::Server) {
    let song = m::Presentation {
        verified,
        id: "song".into(),
        name: "Song".into(),
        library: library.into(),
        groups: vec![m::Group { id: "g1".into(), name: "Verse".into(), color: None, slides: vec![text_slide("s1", "line one"), text_slide("s2", "line two")] }],
        ..Default::default()
    };
    let playlist = m::PlaylistNode { id: "pl".into(), name: "Sunday".into(), children: vec![], items: vec![] };
    let lib = Library::from_model(&m::Library { presentations: vec![song], playlists: vec![playlist], ..Default::default() });
    let mock = Arc::new(Mock { library: Mutex::new(lib.clone()), api: OnceLock::new() });
    let (api, server) = api::start(config, &lib, mock.clone()).unwrap();
    mock.api.set(api.clone()).ok();
    (api, server)
}

type Ws = tokio_tungstenite::WebSocketStream<tokio::net::TcpStream>;

struct Client {
    ws: Ws,
    json: bool,
}

impl Client {
    async fn connect(server: &api::Server, json: bool, hello: pb::Hello, recv_buffer: Option<u32>) -> Client {
        let socket = tokio::net::TcpSocket::new_v4().unwrap();
        if let Some(b) = recv_buffer {
            socket.set_recv_buffer_size(b).unwrap();
        }
        let tcp = socket.connect(server.addr).await.unwrap();
        let (ws, _) = tokio_tungstenite::client_async(format!("ws://{}/api", server.addr), tcp).await.unwrap();
        let mut c = Client { ws, json };
        c.send(pb::client_message::Msg::Hello(pb::Hello { protocol_major: api::PROTOCOL_MAJOR, ..hello })).await;
        c
    }
    async fn send(&mut self, msg: pb::client_message::Msg) {
        let m = pb::ClientMessage { msg: Some(msg) };
        let frame = if self.json { Message::Text(serde_json::to_string(&m).unwrap().into()) } else { Message::Binary(m.encode_to_vec().into()) };
        self.ws.send(frame).await.unwrap();
    }
    async fn request(&mut self, id: u64, body: pb::request::Body) {
        self.send(pb::client_message::Msg::Request(pb::Request { id, body: Some(body) })).await;
    }
    async fn recv(&mut self) -> Msg {
        let frame = tokio::time::timeout(Duration::from_secs(5), self.ws.next()).await.expect("message within 5 s").unwrap().unwrap();
        let m: pb::ServerMessage = match frame {
            Message::Text(t) => {
                assert!(self.json, "a binary client got a text frame");
                serde_json::from_str(t.as_str()).unwrap()
            }
            Message::Binary(b) => {
                assert!(!self.json, "a JSON client got a binary frame");
                pb::ServerMessage::decode(&b[..]).unwrap()
            }
            other => panic!("unexpected frame {other:?}"),
        };
        m.msg.unwrap()
    }
    async fn welcome(&mut self) -> pb::Welcome {
        match self.recv().await {
            Msg::Welcome(w) => w,
            other => panic!("expected Welcome, got {other:?}"),
        }
    }
    /// The next event, skipping telemetry.
    async fn event(&mut self) -> pb::Event {
        loop {
            match self.recv().await {
                Msg::Event(e) => return e,
                Msg::Telemetry(_) => {}
                other => panic!("expected an event, got {other:?}"),
            }
        }
    }
}

fn notice(api: &Api, n: u32) -> u64 {
    api.live(pb::live_event::Kind::PlaylistItemChanged(n))
}

#[tokio::test]
async fn browser_origin_requires_the_access_gateway_even_on_loopback() {
    use tokio_tungstenite::tungstenite::{Error, client::IntoClientRequest};

    let (_, server) = start(64 * 1024);
    let mut request = format!("ws://{}/api", server.addr).into_client_request().unwrap();
    request.headers_mut().insert("origin", "https://mypresenter.gkbj.org".parse().unwrap());
    let error = tokio_tungstenite::connect_async(request).await.unwrap_err();
    assert!(matches!(error, Error::Http(response) if response.status().as_u16() == 403));
}

#[tokio::test]
async fn a_powerpoint_draft_cannot_follow_revision_one_into_another_booth_session() {
    use pb::request::Body;
    use pb::response::Result as Answer;
    let (_api, server) = start(64 * 1024);
    for (minor, json) in [(63, false), (63, true), (62, false), (61, false)] {
        let mut c = Client::connect(&server, json, pb::Hello { protocol_minor: minor, ..Default::default() }, None).await;
        let session = c.welcome().await.session;
        assert!(matches!(c.recv().await, Msg::Snapshot(_)));
        // The mock answers Done for every command that reached it.
        let save = |edit_session| Body::ImportDeck(pb::ImportDeck {
            edit_base: 1, source_revision: 1, edit_session, ..Default::default()
        });
        let press = |expected| Body::Live(pb::LiveCommand {
            cmd: Some(pb::live_command::Cmd::DeckStep(pb::DeckStep::default())), expected,
        });
        for (i, (body, allowed)) in [
            (save("before-restart".into()), false),
            (save(String::new()), minor < 63),
            (save(session), true),
            (press(None), minor < 63),
            (press(Some(pb::RundownTarget { from_position: Some(42), ..Default::default() })), true),
        ].into_iter().enumerate() {
            let id = i as u64 + 1;
            c.request(id, body).await;
            let Msg::Response(r) = c.recv().await else { panic!("expected response") };
            assert_eq!(r.id, id);
            assert!(matches!((allowed, r.result), (true, Some(Answer::Done(_))) | (false, Some(Answer::Error(_)))));
        }
    }
}

#[tokio::test]
async fn reconnect_catches_up_from_the_ring() {
    let (api, server) = start(64 * 1024);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    let w = c.welcome().await;
    assert!(!w.resumed);
    assert!(matches!(c.recv().await, Msg::Snapshot(s) if s.seq == 0 && s.presentations.len() == 1));
    for n in 1..=3 {
        notice(&api, n);
    }
    let seen: Vec<u64> = [c.event().await.seq, c.event().await.seq, c.event().await.seq].into();
    assert_eq!(seen, [1, 2, 3]);
    drop(c);

    notice(&api, 4);
    notice(&api, 5);
    let hello = pb::Hello { resume_session: w.session.clone(), resume_after_seq: 3, ..Default::default() };
    let mut c = Client::connect(&server, false, hello, None).await;
    let w2 = c.welcome().await;
    assert!(w2.resumed, "seq 4 and 5 are in the ring");
    assert_eq!((c.event().await.seq, c.event().await.seq), (4, 5));
    notice(&api, 6);
    assert_eq!(c.event().await.seq, 6, "live events follow the replay without a gap");
}

#[tokio::test]
async fn a_reload_while_offline_requires_a_snapshot_even_without_new_events() {
    let (api, server) = start(64 * 1024);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    let session = c.welcome().await.session;
    assert!(matches!(c.recv().await, Msg::Snapshot(s) if !s.presentations.is_empty()));
    drop(c);
    api.reload(&Library::from_model(&m::Library::default()));
    let hello = pb::Hello { resume_session: session, resume_after_seq: 0, ..Default::default() };
    let mut c = Client::connect(&server, false, hello.clone(), None).await;
    assert!(!c.welcome().await.resumed);
    assert!(matches!(c.recv().await, Msg::Snapshot(s) if s.seq == 1 && s.presentations.is_empty()));
    drop(c);
    let mut c = Client::connect(&server, false, pb::Hello { resume_after_seq: 1, ..hello }, None).await;
    assert!(c.welcome().await.resumed);
}

#[tokio::test]
async fn too_far_behind_or_new_session_gets_a_snapshot() {
    let (api, server) = start(64 * 1024);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    let session = c.welcome().await.session;
    drop(c);
    for n in 0..(api::RING as u32 + 10) {
        notice(&api, n);
    }
    for hello in [
        pb::Hello { resume_session: session.clone(), resume_after_seq: 1, ..Default::default() },
        pb::Hello { resume_session: "an earlier core".into(), resume_after_seq: 5, ..Default::default() },
    ] {
        let latest = notice(&api, 0);
        let mut c = Client::connect(&server, false, hello, None).await;
        assert!(!c.welcome().await.resumed);
        assert!(matches!(c.recv().await, Msg::Snapshot(s) if s.seq == latest));
        let next = notice(&api, 1);
        assert_eq!(c.event().await.seq, next);
    }
}

#[tokio::test]
async fn slow_client_gets_only_the_latest_telemetry() {
    let (api, server) = start(16 * 1024);
    let hello = pb::Hello { telemetry: true, ..Default::default() };
    let mut c = Client::connect(&server, false, hello, Some(4096)).await;
    c.welcome().await;
    c.recv().await; // snapshot
    // 2,000 frames of about 1 KB while the client reads nothing: far more than the socket buffers hold.
    let big = "x".repeat(1000);
    for frame in 1..=2000u64 {
        api.telemetry(pb::Telemetry { frame, stage_message: Some(format!("{frame} {big}")), ..Default::default() });
        if frame % 100 == 0 {
            tokio::time::sleep(Duration::from_millis(10)).await;
        }
    }
    let mut got = 0;
    loop {
        if let Msg::Telemetry(t) = c.recv().await {
            got += 1;
            if t.frame == 2000 {
                break;
            }
        }
    }
    assert!(got < 500, "a slow client should skip stale telemetry, got {got} of 2000");
    // Nothing older arrives after the latest.
    assert!(tokio::time::timeout(Duration::from_millis(200), c.ws.next()).await.is_err());
}

#[tokio::test]
async fn a_stale_revision_is_rejected() {
    let (_api, server) = start(64 * 1024);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    c.welcome().await;
    c.recv().await; // snapshot
    let edit = |base: u64, text: &str| {
        pb::request::Body::EditPresentation(pb::EditPresentation {
            id: "song".into(),
            base_revision: base,
            ops: vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::SetSlideText(pb::SlideText { slide_id: "s2".into(), element: 0, text: text.into() })) }],
            ..Default::default()
        })
    };
    c.request(1, edit(1, "first edit")).await;
    // The event comes before the response, so the editor's own view is current when it sees Done.
    let ev = c.event().await;
    assert!(matches!(ev.kind, Some(pb::event::Kind::PresentationChanged(ref p)) if p.revision == 2));
    assert!(matches!(c.recv().await, Msg::Response(pb::Response { id: 1, result: Some(pb::response::Result::Done(pb::Done { revision: 2, .. })) })));

    c.request(2, edit(1, "made against revision 1")).await;
    match c.recv().await {
        Msg::Response(pb::Response { id: 2, result: Some(pb::response::Result::Error(e)) }) => {
            assert_eq!(e.code(), pb::ErrorCode::StaleRevision);
            assert_eq!(e.current_revision, 2);
        }
        other => panic!("expected STALE_REVISION, got {other:?}"),
    }
    c.request(3, pb::request::Body::GetPresentation(pb::GetPresentation { id: "song".into() })).await;
    match c.recv().await {
        Msg::Response(pb::Response { result: Some(pb::response::Result::Presentation(d)), .. }) => {
            let p = api::convert::presentation_back(&d.presentation.unwrap());
            assert!(matches!(&p.groups[0].slides[1].elements[0], m::Element::Text(t) if t.text == "first edit"));
            assert_eq!(d.revision, 2);
        }
        other => panic!("expected the presentation, got {other:?}"),
    }
}

#[tokio::test]
async fn json_and_binary_clients_see_the_same_events() {
    let (_api, server) = start(64 * 1024);
    let mut bin = Client::connect(&server, false, pb::Hello::default(), None).await;
    let mut json = Client::connect(&server, true, pb::Hello::default(), None).await;
    for c in [&mut bin, &mut json] {
        c.welcome().await;
        c.recv().await; // snapshot
    }
    // A command from the JSON client (as an external tool would send it) and an edit from the binary one.
    json.request(7, pb::request::Body::Live(pb::LiveCommand { expected: None, cmd: Some(pb::live_command::Cmd::GoSlide(pb::GoSlide { presentation_id: "song".into(), index: 1, ..Default::default() })) })).await;
    let a = (bin.event().await, json.event().await);
    assert_eq!(a.0, a.1);
    assert!(matches!(json.recv().await, Msg::Response(pb::Response { id: 7, result: Some(pb::response::Result::Done(_)) })));
    bin.request(8, pb::request::Body::EditPlaylist(pb::EditPlaylist { id: "pl".into(), base_revision: 1, ops: vec![pb::PlaylistOp { op: Some(pb::playlist_op::Op::Rename("Sunday 1".into())) }] })).await;
    let b = (bin.event().await, json.event().await);
    assert_eq!(b.0, b.1);
    assert_eq!((a.0.seq, b.0.seq), (1, 2));
    // The JSON form is canonical proto3 JSON, readable without our generated code.
    let raw = serde_json::to_value(pb::ServerMessage { msg: Some(Msg::Event(a.1)) }).unwrap();
    assert_eq!(raw["event"]["live"]["slideChanged"]["presentationId"], "song");
    assert_eq!(raw["event"]["seq"], "1", "64-bit integers are strings in proto3 JSON");
}

// Who may control the show: a client on another computer must answer the challenge with the token.
// (Loopback stands in for another computer here, with trust_loopback off.)
#[tokio::test]
async fn a_client_without_the_token_is_refused() {
    let token = api::new_token();
    let (_api, server) = start_with(Config { addr: "127.0.0.1:0".parse().unwrap(), token: Some(token.clone()), trust_loopback: false, ..Default::default() });
    for (json, answer) in [(true, Some("wrong-token")), (false, None), (true, Some(token.as_str()))] {
        let mut c = Client::connect(&server, json, pb::Hello::default(), None).await;
        let Msg::AuthChallenge(ch) = c.recv().await else { panic!("expected a challenge") };
        assert!(!ch.salt.is_empty() && !ch.challenge.is_empty());
        let response = answer.map_or(String::new(), |t| api::auth_response(t, &ch.salt, &ch.challenge));
        c.send(pb::client_message::Msg::Authenticate(pb::Authenticate { response })).await;
        match (answer == Some(token.as_str()), c.recv().await) {
            (true, Msg::Welcome(_)) => assert!(matches!(c.recv().await, Msg::Snapshot(_))),
            (false, Msg::Response(r)) => assert!(matches!(r.result, Some(pb::response::Result::Error(e)) if e.code == pb::ErrorCode::Unauthorized as i32)),
            (_, other) => panic!("token {answer:?}: unexpected {other:?}"),
        }
    }
    // a client on this computer is let in without a challenge when loopback is trusted
    let (_api2, local) = start_with(Config { addr: "127.0.0.1:0".parse().unwrap(), token: Some(token), ..Default::default() });
    let mut c = Client::connect(&local, false, pb::Hello::default(), None).await;
    c.welcome().await;
}

// A new token cuts off programs on other computers that used the old one; the old token no longer
// gets in, the new one does.
#[tokio::test]
async fn a_new_token_disconnects_clients_of_the_old_one() {
    let old = api::new_token();
    let (api, server) = start_with(Config { addr: "127.0.0.1:0".parse().unwrap(), token: Some(old.clone()), trust_loopback: false, ..Default::default() });
    async fn join(server: &api::Server, token: &str) -> (Client, Msg) {
        let mut c = Client::connect(server, true, pb::Hello::default(), None).await;
        let Msg::AuthChallenge(ch) = c.recv().await else { panic!("expected a challenge") };
        c.send(pb::client_message::Msg::Authenticate(pb::Authenticate { response: api::auth_response(token, &ch.salt, &ch.challenge) })).await;
        let first = c.recv().await;
        (c, first)
    }
    let (mut c, first) = join(&server, &old).await;
    assert!(matches!(first, Msg::Welcome(_)));
    assert!(matches!(c.recv().await, Msg::Snapshot(_)));
    let new = api::new_token();
    api.set_token(Some(new.clone()));
    loop {
        match c.recv().await {
            Msg::Response(r) => {
                assert!(matches!(r.result, Some(pb::response::Result::Error(e)) if e.code == pb::ErrorCode::Unauthorized as i32));
                break;
            }
            Msg::Telemetry(_) | Msg::Event(_) => {}
            other => panic!("unexpected {other:?}"),
        }
    }
    let (_, refused) = join(&server, &old).await;
    assert!(matches!(refused, Msg::Response(_)));
    let (_, welcomed) = join(&server, &new).await;
    assert!(matches!(welcomed, Msg::Welcome(_)));
}

#[tokio::test]
async fn library_search_after_reload_reads_new_text_even_if_id_and_revision_match() {
    let (api, server) = start(64 * 1024);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    c.welcome().await;
    assert!(matches!(c.recv().await, Msg::Snapshot(_)));
    for (id, query, title) in [(1, "line one", "Song"), (2, "anugerah", "Lagu baru")] {
        if id == 2 {
            let song = m::Presentation {
                id: "song".into(), name: title.into(), library: "Song".into(),
                groups: vec![m::Group { slides: vec![text_slide("s1", "Anugerah")], ..Default::default() }],
                ..Default::default()
            };
            api.reload(&Library::from_model(&m::Library { presentations: vec![song], ..Default::default() }));
            assert!(matches!(c.recv().await, Msg::Snapshot(_)));
        }
        c.request(id, pb::request::Body::SearchLibrary(pb::SearchLibrary {
            query: query.into(), limit: 1, ..Default::default()
        })).await;
        let Msg::Response(pb::Response { result: Some(pb::response::Result::LibraryHits(r)), .. }) =
            c.recv().await else { panic!("expected library hits") };
        assert_eq!(r.total, 1);
        assert_eq!(r.hits[0].name, title);
    }
}

// Settings moves the API (another port or interface): a request asked before the move is answered,
// then the client is closed with the new address and gets in there; the old address is closed. A
// bind that fails keeps the old address.
#[tokio::test]
async fn the_api_moves_without_losing_an_answer() {
    let (api, mut server) = start(64 * 1024);
    let old = server.addr;
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    c.welcome().await;
    assert!(matches!(c.recv().await, Msg::Snapshot(_)));
    c.request(7, pb::request::Body::GetPlaylists(pb::GetPlaylists {})).await;
    let new = tokio::task::spawn_blocking(move || {
        let at = server.rebind("127.0.0.1:0".parse().unwrap()).unwrap();
        (at, server)
    });
    let (at, mut server) = new.await.unwrap();
    assert_ne!(at.port(), old.port());
    let mut answered = false;
    let close = loop {
        match tokio::time::timeout(Duration::from_secs(5), c.ws.next()).await.unwrap() {
            Some(Ok(Message::Close(Some(f)))) => break f,
            Some(Ok(Message::Binary(b))) => {
                answered |= matches!(pb::ServerMessage::decode(&b[..]).unwrap().msg, Some(Msg::Response(r)) if r.id == 7);
            }
            other => panic!("unexpected {other:?}"),
        }
    };
    assert!(answered, "the request asked before the move was answered first");
    assert_eq!((u16::from(close.code), close.reason.as_str()), (4001, at.to_string().as_str()));
    assert!(tokio::net::TcpStream::connect(old).await.is_err(), "the old address is closed");
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    assert!(matches!(c.recv().await, Msg::Welcome(_)));
    // a whole new library reaches connected clients as a snapshot
    let lib = Library::from_model(&m::Library { presentations: vec![], ..Default::default() });
    assert!(matches!(c.recv().await, Msg::Snapshot(s) if s.presentations.len() == 1));
    api.reload(&lib);
    loop {
        match c.recv().await {
            Msg::Snapshot(s) => break assert!(s.presentations.is_empty()),
            Msg::Telemetry(_) => {}
            other => panic!("unexpected {other:?}"),
        }
    }
    // an address that cannot be bound: the error, and the server stays where it was
    let taken = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let busy = taken.local_addr().unwrap();
    let kept = tokio::task::spawn_blocking(move || (server.rebind(busy), server)).await.unwrap();
    assert!(kept.0.is_err());
    assert_eq!(kept.1.addr, at);
    assert!(tokio::net::TcpStream::connect(at).await.is_ok());
}

#[tokio::test]
async fn the_api_moves_between_interfaces_on_the_same_port() {
    // Ask the OS for a port available on all interfaces. With a loopback-only
    // allocation an unrelated connection can already own it on another interface.
    let (_, mut server) = start_with(Config {
        addr: "0.0.0.0:0".parse().unwrap(), ..Default::default()
    });
    let wide = server.addr;
    let at = std::net::SocketAddr::from(([127, 0, 0, 1], wide.port()));
    assert_eq!(server.rebind(at).unwrap(), at);
    assert!(tokio::net::TcpStream::connect(at).await.is_ok());
    // The previous socket may have to close before the wider one can bind.
    let rejected = server.rebind_with(wide, || Err("startup unavailable".into())).unwrap_err();
    assert_eq!(rejected.to_string(), "startup unavailable");
    assert_eq!(server.addr, at);
    assert!(tokio::net::TcpStream::connect(at).await.is_ok());
    let moved = tokio::task::spawn_blocking(move || (server.rebind(wide), server)).await.unwrap();
    assert_eq!(moved.0.unwrap(), wide);
    assert!(tokio::net::TcpStream::connect(at).await.is_ok(), "127.0.0.1 still reaches 0.0.0.0");
}

#[test]
fn changing_startup_and_the_api_together_requires_a_bound_port() {
    use std::sync::atomic::{AtomicUsize, Ordering};
    let loopback = "127.0.0.1:0".parse().unwrap();
    let (_, mut server) = start_with(Config { addr: loopback, ..Default::default() });
    let original = server.addr;
    let (_, other) = start_with(Config { addr: loopback, ..Default::default() });
    let writes = Arc::new(AtomicUsize::new(0));
    let count = writes.clone();
    let apply = move || {
        count.fetch_add(1, Ordering::SeqCst);
        Ok(())
    };
    assert!(server.rebind_with(other.addr, apply.clone()).is_err());
    assert_eq!(writes.load(Ordering::SeqCst), 0);
    assert_eq!(server.addr, original);
    assert!(std::net::TcpStream::connect(original).is_ok());
    let changed = server.rebind_with(loopback, apply).unwrap();
    assert_eq!(writes.load(Ordering::SeqCst), 1);
    assert_ne!(changed, original);
    assert!(std::net::TcpStream::connect(changed).is_ok());
}

// ---------------------------------------------------------------- the spelling net

fn data() -> std::path::PathBuf {
    std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../data")
}

/// What the core does once its data has loaded: the spelling net, and a Bible for scripture (an invented one).
fn with_spelling(api: &Api) {
    let house = engine::spelling::House::load(&data()).unwrap();
    api.set_spelling(engine::spelling::net::Net::new(house, &m::Library::default()));
    let bible: engine::bible::Bible = serde_json::from_str(&std::fs::read_to_string(data().join("../engine/tests/data/bible-id.json")).unwrap()).unwrap();
    api.set_bibles(vec![bible]);
}

use pb::presentation_op::Op;

fn set_text(slide: &str, text: &str) -> Op {
    Op::SetSlideText(pb::SlideText { slide_id: slide.into(), element: 0, text: text.into() })
}

impl Client {
    /// Sends an edit; returns its event (on success) and the answer.
    async fn edit(&mut self, id: u64, base: u64, ops: Vec<Op>, confirm: bool) -> (Option<pb::PresentationChanged>, Result<u64, pb::Error>) {
        let ops = ops.into_iter().map(|op| pb::PresentationOp { op: Some(op) }).collect();
        self.request(id, pb::request::Body::EditPresentation(pb::EditPresentation { id: "song".into(), base_revision: base, ops, confirm_meaning_change: confirm, ..Default::default() })).await;
        let mut event = None;
        loop {
            match self.recv().await {
                Msg::Event(pb::Event { kind: Some(pb::event::Kind::PresentationChanged(c)), .. }) => event = Some(c),
                Msg::Response(pb::Response { result: Some(pb::response::Result::Done(d)), .. }) => return (event, Ok(d.revision)),
                Msg::Response(pb::Response { result: Some(pb::response::Result::Error(e)), .. }) => return (event, Err(e)),
                _ => {}
            }
        }
    }
}

fn text_of(ev: &pb::PresentationChanged) -> String {
    match ev.ops.iter().find_map(|o| match &o.op {
        Some(Op::SetSlideText(t)) => Some(t.text.clone()),
        _ => None,
    }) {
        Some(t) => t,
        None => panic!("no text op in {ev:?}"),
    }
}

async fn spelling_client() -> (Api, api::Server, Client) {
    spelling_client_for("Song").await
}

async fn spelling_client_for(library: &str) -> (Api, api::Server, Client) {
    let (api, server) = start_with_library(Config {
        addr: "127.0.0.1:0".parse().unwrap(), send_buffer: 64 * 1024, ..Default::default()
    }, library);
    with_spelling(&api);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    c.welcome().await;
    c.recv().await; // snapshot
    (api, server, c)
}

#[tokio::test]
async fn first_lyric_review_waits_for_the_dictionary_while_live_still_works() {
    use pb::{request::Body, response::Result as Answer};
    let (api, server) = start(64 * 1024);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    c.welcome().await;
    assert!(matches!(c.recv().await, Msg::Snapshot(_)));
    c.request(1, Body::ProposeSong(pb::ProposeSong {
        name: "New".into(), library: "Song".into(), text: "di bebaskan\ndi bangkit kan".into(),
        check_references: true, ..Default::default()
    })).await;
    c.request(2, Body::Live(pb::LiveCommand {
        expected: None,
        cmd: Some(pb::live_command::Cmd::GoSlide(pb::GoSlide { presentation_id: "song".into(), index: 1, ..Default::default() })),
    })).await;
    loop {
        if let Msg::Response(r) = c.recv().await {
            assert_eq!(r.id, 2, "the lyric request must not return uncorrected text");
            assert!(matches!(r.result, Some(Answer::Done(_))));
            break;
        }
    }
    let house = engine::spelling::House::load(&data()).unwrap();
    api.set_spelling(engine::spelling::net::Net::new(house, &m::Library::default()));
    loop {
        if let Msg::Response(r) = c.recv().await {
            assert_eq!(r.id, 1);
            let Some(Answer::SongProposal(song)) = r.result else { panic!("expected lyrics"); };
            let doc = api::convert::presentation_back(&song.presentation.unwrap());
            let words: Vec<_> = doc.slides_in_order().iter().flat_map(|s| &s.elements).filter_map(|e| {
                if let m::Element::Text(t) = e { Some(t.text.as_str()) } else { None }
            }).collect();
            assert_eq!(words.join("\n"), "Dibebaskan\nDibangkitkan");
            break;
        }
    }
}

#[tokio::test]
async fn a_song_added_without_internet_stays_marked_until_a_check_answers() {
    use pb::{presentation_op::Op, request::Body, response::Result as Answer};
    async fn ask(c: &mut Client, id: u64, body: Body) -> Answer {
        c.request(id, body).await;
        loop {
            if let Msg::Response(r) = c.recv().await && r.id == id { return r.result.unwrap(); }
        }
    }
    let (_api, _server, mut c) = spelling_client_for("Song").await;
    let propose = |name: &str| Body::ProposeSong(pb::ProposeSong {
        name: name.into(), library: "Song".into(), text: "Kasih setia\nSelamanya".into(), ..Default::default()
    });
    let Answer::SongProposal(online) = ask(&mut c, 1, propose("Online")).await else { panic!("expected a song") };
    assert!(!online.presentation.unwrap().lyrics_unchecked);
    let Answer::SongProposal(song) = ask(&mut c, 2, propose("Offline")).await else { panic!("expected a song") };
    assert_eq!(song.review.unwrap().status(), pb::LyricReferenceStatus::Unavailable);
    let mut draft = song.presentation.unwrap();
    assert!(draft.lyrics_unchecked);

    let id = draft.id.clone();
    let edit = |base_revision, op| Body::EditPresentation(pb::EditPresentation {
        id: id.clone(), base_revision, ops: vec![pb::PresentationOp { op: Some(op) }], ..Default::default()
    });
    assert!(matches!(ask(&mut c, 3, edit(0, Op::Replace(draft.clone()))).await, Answer::Done(_)));
    draft.lyrics_unchecked = false; // an editor that does not know the mark
    let Answer::Done(saved) = ask(&mut c, 4, edit(1, Op::Replace(draft))).await else { panic!("expected a save") };
    let marked = |answer| {
        let Answer::Presentations(list) = answer else { panic!("expected the library") };
        list.items.iter().find(|p| p.id == id).unwrap().lyrics_unchecked
    };
    let list = || Body::ListPresentations(Default::default());
    assert!(marked(ask(&mut c, 5, list()).await));
    assert!(matches!(ask(&mut c, 6, edit(saved.revision, Op::LyricsChecked(pb::Empty {}))).await, Answer::Done(_)));
    assert!(!marked(ask(&mut c, 7, list()).await));
}

#[tokio::test]
async fn manually_edited_lyrics_wait_for_explicit_review() {
    for library in ["Song", "SING"] {
        let (_api, _server, mut c) = spelling_client_for(library).await;
        let typed = "Indah rencanaMu di bebaskan\ndi bangkit kan ";
        let (ev, r) = c.edit(1, 1, vec![set_text("s1", typed)], false).await;
        assert_eq!(r.unwrap(), 2);
        let ev = ev.unwrap();
        assert_eq!(text_of(&ev), typed);
        assert!(ev.corrections.is_empty());
    }
}

#[tokio::test]
async fn typed_announcement_is_corrected_recorded_and_undone() {
    let (_api, _server, mut c) = spelling_client_for("Announcement").await;
    // the word being typed stays as typed
    let (ev, r) = c.edit(1, 1, vec![set_text("s1", "Indah rencanaMu")], false).await;
    assert_eq!((r.unwrap(), text_of(ev.as_ref().unwrap()).as_str()), (2, "Indah rencanaMu"));
    assert!(ev.unwrap().corrections.is_empty());
    // a space finishes it: corrected, listed in the event with its rule, saved with the document
    let (ev, _) = c.edit(2, 2, vec![set_text("s1", "Indah rencanaMu ")], false).await;
    let ev = ev.unwrap();
    assert_eq!(text_of(&ev), "Indah rencana-Mu ");
    let fix = &ev.corrections[0];
    assert_eq!((fix.rule.as_str(), fix.before.as_str(), fix.after.as_str(), fix.auto), ("god.hyphen", "rencanaMu", "rencana-Mu", true));
    // Undo gives the exact text back ...
    let (ev, _) = c.edit(3, 3, vec![Op::UndoCorrections(pb::UndoCorrections { ids: vec![fix.id] })], false).await;
    assert_eq!(text_of(&ev.unwrap()), "Indah rencanaMu ");
    // ... and the decision holds for this box while typing goes on
    let (ev, _) = c.edit(4, 4, vec![set_text("s1", "Indah rencanaMu Tuhan ")], false).await;
    let ev = ev.unwrap();
    assert_eq!(text_of(&ev), "Indah rencanaMu Tuhan ");
    assert!(ev.corrections.is_empty());
}

#[tokio::test]
async fn suggestions_are_accepted_as_edits_with_a_record() {
    let (_api, _server, mut c) = spelling_client().await;
    c.edit(1, 1, vec![set_text("s2", "Kau tebus kami\n")], false).await.1.unwrap();
    c.request(2, pb::request::Body::GetSuggestions(pb::GetSuggestions { presentation_id: "song".into() })).await;
    let items = match c.recv().await {
        Msg::Response(pb::Response { result: Some(pb::response::Result::Suggestions(s)), .. }) => s.items,
        other => panic!("expected Suggestions, got {other:?}"),
    };
    let item = items.iter().find(|i| i.rule == "proclitic.join.root").expect("a held ku/kau join").clone();
    assert_eq!((item.after.as_str(), item.private), ("Kautebus", false));
    let (ev, r) = c.edit(3, 2, vec![Op::ApplySuggestion(item)], false).await;
    let ev = ev.unwrap();
    assert_eq!((r.unwrap(), text_of(&ev).as_str()), (3, "Kautebus kami\n"));
    assert_eq!((ev.corrections[0].rule.as_str(), ev.corrections[0].decided_by.as_str()), ("proclitic.join.root", "operator"));
}

#[tokio::test]
async fn a_verified_song_asks_before_a_pronoun_changes() {
    let (api, server) = start_with_song(Config {
        addr: "127.0.0.1:0".parse().unwrap(), ..Default::default()
    }, "Song", true);
    with_spelling(&api);
    let mut c = Client::connect(&server, false, pb::Hello::default(), None).await;
    c.welcome().await;
    c.recv().await;
    assert!(c.edit(9, 1, vec![Op::SetVerified(false)], false).await.1.is_err());
    c.edit(1, 1, vec![set_text("s1", "Kasih-Mu besar\n")], false).await.1.unwrap();
    let (ev, r) = c.edit(2, 2, vec![set_text("s1", "Kasihku besar\n")], false).await;
    assert!(ev.is_none());
    let e = r.unwrap_err();
    assert_eq!(e.code(), pb::ErrorCode::ConfirmMeaningChange);
    assert_eq!((e.meaning_changes[0].before.as_str(), e.meaning_changes[0].after.as_str()), ("Kasih-Mu", "Kasihku"));
    // the operator confirms: the edit goes through
    let (ev, r) = c.edit(3, 2, vec![set_text("s1", "Kasihku besar\n")], true).await;
    assert_eq!((r.unwrap(), text_of(&ev.unwrap()).as_str()), (3, "Kasihku besar\n"));
}

#[tokio::test]
async fn scripture_from_the_bible_is_never_corrected() {
    let (_api, _server, mut c) = spelling_client().await;
    c.request(1, pb::request::Body::MakeScripture(pb::MakeScripture { bible: "UJI".into(), reference: "Roma 5:8".into(), ..Default::default() })).await;
    let (doc, ev) = loop {
        match c.recv().await {
            Msg::Event(pb::Event { kind: Some(pb::event::Kind::PresentationChanged(ev)), .. }) => match c.recv().await {
                Msg::Response(pb::Response { result: Some(pb::response::Result::Presentation(d)), .. }) => break (d, ev),
                other => panic!("expected the presentation, got {other:?}"),
            },
            Msg::Event(_) | Msg::Telemetry(_) => {}
            other => panic!("unexpected {other:?}"),
        }
    };
    assert!(ev.corrections.is_empty());
    let stored = api::convert::presentation_back(&doc.presentation.unwrap());
    let verse = "Allah menunjukkan kasih-Nya kepada kita: Kristus mati untuk kita ketika kita masih jauh dari-Nya.";
    assert!(matches!(&stored.groups[0].slides[0].elements[0], m::Element::Text(t) if t.text.contains(verse)));
    c.request(2, pb::request::Body::GetSuggestions(pb::GetSuggestions { presentation_id: stored.id.clone() })).await;
    match c.recv().await {
        Msg::Response(pb::Response { result: Some(pb::response::Result::Suggestions(s)), .. }) => assert!(s.items.is_empty(), "{:?}", s.items),
        other => panic!("expected Suggestions, got {other:?}"),
    }
}

/// The prep job's document (core::prep) replaces the stored one only at its base revision, and its
/// event lists the corrections, so clients offer Undo as for an edit.
#[test]
fn a_prepared_song_is_stored_only_at_its_base_revision() {
    let song = m::Presentation {
        id: "song".into(),
        name: "Hormat".into(),
        library: "Song".into(),
        groups: vec![m::Group { id: "g1".into(), name: "Verse".into(), color: None, slides: vec![text_slide("s1", "Ketiga-nya yang esa")] }],
        ..Default::default()
    };
    let mut lib = Library::from_model(&m::Library { presentations: vec![song], ..Default::default() });
    let mut doc = (*lib.presentation("song").unwrap().doc).clone();
    // what the stage prepared: the hymnal's verdict, applied by the net with a record
    doc.reference = Some(m::LyricReference {
        source: "https://alkitab.app/KPPK/391".into(),
        keep: vec!["Ketiga-Nya".into()],
        places: vec![m::ReferencePlace { slide_id: "s1".into(), element: 0, before: "Ketiga-nya yang esa".into(), after: "Ketiga-Nya yang Esa".into(), occurrence: 0 }],
        ..Default::default()
    });
    let house = engine::spelling::House::load(&data()).unwrap();
    let net = engine::spelling::net::Net::new(house, &m::Library::default());
    let made = engine::spelling::net::correct_presentation(&net, &mut doc, &[]);
    let prepared = api::Prepared { id: "song".into(), base_revision: 1, doc: Arc::new(doc), corrections: made };
    let (kind, revision) = lib.apply_prepared(&prepared).unwrap();
    assert_eq!(revision, 2);
    let pb::event::Kind::PresentationChanged(ev) = kind else { panic!("not a change: {kind:?}") };
    assert!(ev.corrections.iter().any(|c| c.rule == "reference" && c.after == "Ketiga-Nya yang Esa"));
    assert!(matches!(ev.ops[0].op, Some(Op::Replace(_))));
    let stored = lib.presentation("song").unwrap();
    let m::Element::Text(t) = &stored.doc.groups[0].slides[0].elements[0] else { panic!() };
    assert_eq!(t.text, "Ketiga-Nya yang Esa");
    // edited since (or applied once already): refused, the prep job looks again
    let err = lib.apply_prepared(&prepared).unwrap_err();
    assert_eq!(err.code, pb::ErrorCode::StaleRevision as i32);
}

#[test]
fn deleting_a_source_requires_removing_its_last_reference() {
    use pb::{edit_rundown::Change as R, edit_template::Change as T, presentation_op::Op};
    let mut lib = Library::from_model(&m::Library {
        presentations: vec![m::Presentation { id: "song".into(), library: "Song".into(), ..Default::default() }],
        ..Default::default()
    });
    let delete = pb::EditPresentation {
        id: "song".into(), base_revision: lib.presentation("song").unwrap().revision,
        ops: vec![pb::PresentationOp { op: Some(Op::Delete(pb::Empty {})) }], ..Default::default()
    };
    let group = pb::Segment {
        id: "first".into(), name: "Opening".into(),
        items: vec![pb::Item {
            id: "card".into(), kind: Some(pb::item::Kind::Presentation(pb::PresentationItem {
                presentation_id: Some("song".into()), ..Default::default()
            })), ..Default::default()
        }], ..Default::default()
    };
    lib.apply_template(&pb::EditTemplate {
        id: "t".into(), change: Some(T::Replace(pb::Template {
            name: "Template".into(), segments: vec![group], ..Default::default()
        })), ..Default::default()
    }).unwrap();
    assert_eq!(lib.apply_presentation(&delete).unwrap_err().message, "PRESENTATION_IN_USE");
    lib.apply_rundown(&pb::EditRundown {
        id: "r".into(), change: Some(R::Create(pb::NewRundown {
            template_id: "t".into(), name: "Service".into(), date: "2026-12-20".into(), ..Default::default()
        })), ..Default::default()
    }).unwrap();
    lib.apply_template(&pb::EditTemplate {
        id: "t".into(), base_revision: 1, change: Some(T::Delete(pb::Empty {})),
    }).unwrap();
    assert_eq!(lib.apply_presentation(&delete).unwrap_err().message, "PRESENTATION_IN_USE");
    let mut r = lib.rundown_pb(lib.rundown("r").unwrap());
    assert!(matches!(&r.segments[0].items[0].kind, Some(pb::item::Kind::Presentation(p)) if p.presentation_id.as_deref() == Some("song")));
    r.archived = true;
    lib.apply_rundown(&pb::EditRundown {
        id: r.id.clone(), base_revision: r.revision, change: Some(R::Replace(r)), ..Default::default()
    }).unwrap();
    assert!(!lib.rundown("r").unwrap().doc.archived);
    lib.apply_rundown(&pb::EditRundown {
        id: "r".into(), base_revision: lib.rundown("r").unwrap().revision,
        change: Some(R::Delete(pb::Empty {})), ..Default::default()
    }).unwrap();
    assert!(lib.presentation("song").is_some());
    lib.apply_presentation(&delete).unwrap();
    assert!(lib.presentation("song").is_none());
}

#[test]
fn stale_edits_never_match_recreated_documents_or_a_different_plan_kind() {
    use pb::{edit_rundown::Change as R, edit_template::Change as T, presentation_op::Op};
    let mut lib = Library::default();
    let song = |base_revision, op| pb::EditPresentation {
        id: "song".into(), base_revision,
        ops: vec![pb::PresentationOp { op: Some(op) }], ..Default::default()
    };
    let service = |base_revision, change| pb::EditRundown {
        id: "plan".into(), base_revision, change: Some(change), ..Default::default()
    };
    let template = |base_revision, change| pb::EditTemplate {
        id: "plan".into(), base_revision, change: Some(change)
    };
    let put_song = || Op::Replace(pb::Presentation { name: "Song".into(), ..Default::default() });
    let put_service = || R::Replace(pb::Rundown { name: "Service".into(), ..Default::default() });
    let put_template = || T::Replace(pb::Template { name: "Template".into(), ..Default::default() });
    let mut old = Vec::new();
    for _ in 0..8 {
        let (_, s) = lib.apply_presentation(&song(0, put_song())).unwrap();
        let (_, r) = lib.apply_rundown(&service(0, put_service())).unwrap();
        assert!(lib.apply_template(&template(0, put_template())).is_err());
        for &(prev_song, prev_rundown, _) in &old {
            assert_eq!(lib.apply_presentation(&song(prev_song, put_song())).unwrap_err().current_revision, s);
            assert_eq!(lib.apply_rundown(&service(prev_rundown, put_service())).unwrap_err().current_revision, r.revision);
        }
        lib.apply_presentation(&song(s, Op::Delete(pb::Empty {}))).unwrap();
        lib.apply_rundown(&service(r.revision, R::Delete(pb::Empty {}))).unwrap();
        let (_, t) = lib.apply_template(&template(0, put_template())).unwrap();
        assert!(lib.apply_rundown(&service(0, put_service())).is_err());
        for &(_, _, prev_template) in &old {
            assert_eq!(lib.apply_template(&template(prev_template, put_template())).unwrap_err().current_revision, t.revision);
        }
        lib.apply_template(&template(t.revision, T::Delete(pb::Empty {}))).unwrap();
        old.push((s, r.revision, t.revision));
        lib = Library::replacement(&m::Library::default(), &lib);
    }
    let (_, s) = lib.apply_presentation(&song(0, put_song())).unwrap();
    let (_, r) = lib.apply_rundown(&service(0, put_service())).unwrap();
    // Restore a backup from before those IDs existed, then create them again.
    let mut restored = Library::replacement(&m::Library::default(), &lib);
    let (_, new_song) = restored.apply_presentation(&song(0, put_song())).unwrap();
    let (_, new_plan) = restored.apply_rundown(&service(0, put_service())).unwrap();
    assert!(new_song > s && new_plan.revision > r.revision);
    assert!(restored.apply_presentation(&song(s, put_song())).is_err());
    assert!(restored.apply_rundown(&service(r.revision, put_service())).is_err());
}

#[test]
fn content_reload_keeps_the_latest_plan_revision_and_live_checkpoint() {
    let mut current = Library::default();
    let edit = |base_revision, name: &str| pb::EditRundown {
        id: "morning".into(), base_revision,
        change: Some(pb::edit_rundown::Change::Replace(pb::Rundown { name: name.into(), ..Default::default() })),
        ..Default::default()
    };
    current.apply_rundown(&edit(0, "Initial")).unwrap();
    let mut imported = Library::replacement(&m::Library::default(), &current);
    current.apply_rundown(&edit(1, "Edited during import")).unwrap();
    current.set_progress("morning", &m::Progress { run: 4, ..Default::default() });
    imported.retain_plans_from(&current);
    let active = imported.rundown("morning").unwrap();
    assert_eq!(active.doc.name, "Edited during import");
    assert_eq!(active.doc.progress.run, 4);
    assert_eq!(active.revision, 2);
    assert!(imported.apply_rundown(&edit(1, "Old draft")).is_err());
    assert!(imported.apply_rundown(&edit(2, "Next edit")).is_ok());
}
