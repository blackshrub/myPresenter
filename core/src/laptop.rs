//! The speaker's laptop. Chrome or Edge on the laptop opens the gateway's /laptop page with this
//! booth's code and sends its screen and sound to this PC over WebRTC. The gateway carries only the
//! offer and the answer (remote.rs). ICE picks the shortest path that works: straight over the LAN
//! when the laptop is on the church's network, straight through both routers when they allow it,
//! and otherwise through the gateway's TURN server, which the laptop's browser relays through. This
//! PC only asks that server for its public address (public_address, one STUN request) and names it
//! in the answer: the laptop tries it for a direct path, and the relay lets through only addresses
//! the answer names. One relay, on the laptop's side, keeps both ends on the same path: with a relay
//! on each side Chrome and str0m chose different ones, and this PC's feedback (requests for lost
//! packets and keyframes, bandwidth reports) went where Chrome did not listen.
//!
//! Pictures decode on their own thread with FFmpeg (low delay, no frame threads), are scaled into
//! 1920x1080 with black bars when the laptop's shape differs, and go to every open view, newest
//! first. Opus sound decodes on another thread for the mixer (audio::source::OpusLive). Only a
//! live laptop card shows the picture (cue.rs): a connection alone puts nothing on air. The page's
//! "air" data channel gets "on" or "off" whenever that changes, and "bye" when either end stops.

use std::io::ErrorKind;
use std::net::{IpAddr, Ipv4Addr, SocketAddr, ToSocketAddrs, UdpSocket};
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicUsize, Ordering::Relaxed};
use std::sync::mpsc::{Receiver, RecvTimeoutError, SyncSender, TrySendError, channel, sync_channel};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, Instant};

use api::pb;
use engine::model::{Element, Slide};
use ffmpeg_next as ff;
use renderer::video::{Frame, Pixels, VideoSource};
use str0m::change::SdpOffer;
use str0m::format::Codec;
use str0m::media::{KeyframeRequestKind, MediaKind, Mid};
use str0m::net::{Protocol, Receive};
use str0m::channel::ChannelId;
use str0m::{Candidate, Event, IceConnectionState, Input, Output, Rtc, RtcConfig};

/// The path the operator app knows. Inside the booth each share has its own picture and sound.
pub const KEY: &str = "laptop:";

pub(crate) fn share_in(path: &str) -> Option<u64> {
    path.strip_prefix(KEY)?.parse().ok()
}
/// Every picture reaches the renderer at this size, so a laptop that changes its size mid-stream
/// (Chrome adapts it; a 16:10 screen; another window) never needs new textures.
pub const SIZE: (u32, u32) = (1920, 1080);
/// A laptop that sent nothing for this long has gone: another one may connect.
const SILENT_MS: u64 = 3_000;
/// The connection ends after this long without a packet.
const GONE_MS: u64 = 10_000;
/// Sound kept ahead of the mixer: 60 ms at 48 kHz.
const SOUND_AHEAD: usize = 2_880;
/// Pictures waiting for the decoder before the stream skips to its next keyframe (about 100 ms).
const BACKLOG: usize = 6;
/// How long a laptop that dropped without the speaker stopping counts as connecting again: its page
/// keeps trying, and comes back by itself when its network does.
const RETURN_MS: u64 = 60_000;
/// STUN's fixed value in every message (RFC 8489).
const MAGIC: u32 = 0x2112_A442;

/// A frozen picture from the previous speaker is not the current laptop on air.
pub fn on_card(slide: &Slide) -> bool {
    slide.elements.iter().any(|e| matches!(e, Element::Video { path, .. } if share_in(path) == Some(input().share())))
}

pub fn input() -> &'static Laptop {
    static INPUT: OnceLock<Laptop> = OnceLock::new();
    INPUT.get_or_init(Laptop::default)
}

fn now_ms() -> u64 {
    static START: OnceLock<Instant> = OnceLock::new();
    START.get_or_init(Instant::now).elapsed().as_millis() as u64
}

/// The gateway's TURN server (gateway/laptop.py). The laptop's page relays through it; this PC asks
/// it only for its public address.
#[derive(Clone, Debug, Default, serde::Deserialize)]
pub struct Turn {
    pub urls: Vec<String>,
}

impl Turn {
    /// The address of each turn: URL over UDP, in order (the port is 3478 unless the URL names one).
    /// The second server stands in when the first does not answer.
    pub(crate) fn servers(&self) -> impl Iterator<Item = SocketAddr> + '_ {
        self.urls.iter().filter_map(|url| {
            let rest = url.strip_prefix("turn:")?;
            let (host, query) = rest.split_once('?').unwrap_or((rest, ""));
            if !matches!(query, "" | "transport=udp") {
                return None;
            }
            let host = if host.contains(':') { host.to_owned() } else { format!("{host}:3478") };
            host.to_socket_addrs().ok()?.find(SocketAddr::is_ipv4)
        })
    }
}

#[derive(Default)]
struct Pictures {
    /// The open views: the live output, the Next monitor, the editor.
    views: Vec<SyncSender<Frame>>,
    /// The share's last picture, for a view that opens later. A still screen sends no new one.
    last: Option<Frame>,
}

#[derive(Default)]
struct Shares {
    /// The stop flag of the current connection and the page that made it.
    current: Option<(Arc<AtomicBool>, String)>,
    dismissed: String,
}

impl Shares {
    fn check(&self, from: &str, recent: bool) -> Result<(), &'static str> {
        if !from.is_empty() && self.dismissed == from {
            return Err("ended");
        }
        if recent && self.current.as_ref().is_some_and(|(stop, page)| !stop.load(Relaxed) && (from.is_empty() || page != from)) {
            return Err("busy");
        }
        Ok(())
    }
}

#[derive(Default)]
pub struct Laptop {
    /// The gateway's code and the page that takes it; empty while the gateway is out of reach.
    code: Mutex<(String, String)>,
    session: Mutex<Shares>,
    /// Changes when a share ends, never when its network reconnects.
    share: AtomicU64,
    pictures: Mutex<Pictures>,
    sound: Mutex<Option<audio::source::Live>>,
    /// The connection the counters below describe.
    current: AtomicU64,
    state: AtomicU32,
    /// Width << 16 | height of the laptop's picture.
    size: AtomicU32,
    fps: AtomicU32,
    last_packet: AtomicU64,
    last_sound: AtomicU64,
    /// When a showing laptop dropped without the speaker stopping (0: it did not).
    lost: AtomicU64,
    /// A laptop card is on air (the frame loop): the page tells the speaker.
    on_air: AtomicBool,
}

impl Laptop {
    pub fn share(&self) -> u64 {
        self.share.load(Relaxed)
    }

    pub(crate) fn path(&self) -> String {
        format!("{KEY}{}", self.share())
    }

    /// The code the gateway gave this booth; empty when the gateway is out of reach.
    pub fn set_code(&self, code: &str, page: &str) {
        if let Ok(mut c) = self.code.lock() {
            *c = (code.to_owned(), page.to_owned());
        }
    }

    pub fn status(&self) -> pb::LaptopStatus {
        let (code, url) = self.code.lock().map(|c| c.clone()).unwrap_or_default();
        let quiet = now_ms().saturating_sub(self.last_packet.load(Relaxed)) > SILENT_MS;
        let state = match self.state.load(Relaxed) {
            s if s == pb::LaptopState::Connected as u32 && !quiet => pb::LaptopState::Connected,
            // A showing laptop that went quiet or dropped: its page is connecting again.
            s if s == pb::LaptopState::Connected as u32 => pb::LaptopState::Connecting,
            s if s == pb::LaptopState::Connecting as u32 => pb::LaptopState::Connecting,
            _ if self.lost.load(Relaxed) > 0 && now_ms().saturating_sub(self.lost.load(Relaxed)) < RETURN_MS => {
                pb::LaptopState::Connecting
            }
            _ => pb::LaptopState::Waiting,
        };
        let connected = state == pb::LaptopState::Connected;
        let size = if connected { self.size.load(Relaxed) } else { 0 };
        let last_sound = self.last_sound.load(Relaxed);
        pb::LaptopStatus {
            code,
            url,
            state: state as i32,
            width: size >> 16,
            height: size & 0xffff,
            fps: if connected { f32::from_bits(self.fps.load(Relaxed)).round() } else { 0.0 },
            sound: connected && last_sound != 0 && now_ms().saturating_sub(last_sound) < 1_000,
            holding_previous: false, // the frame loop checks which share is on the card
        }
    }

    pub fn set_on_air(&self, on: bool) {
        self.on_air.store(on, Relaxed);
    }

    /// Answers a laptop's offer and starts receiving. `from` names the page that sent it: the same
    /// page takes its connection back at once after its network dropped. With `turn`, this PC
    /// first asks the server for its public address (up to 0.6 s each), for a laptop on another network.
    /// Errors as the gateway relays them: "busy" (another laptop is
    /// sending), "ended" (the operator disconnected this share), "bad" (not an offer this booth can
    /// take), "off" (no address).
    pub fn offer(&'static self, sdp: &str, from: &str, turn: Option<&Turn>) -> Result<String, &'static str> {
        let offer = SdpOffer::from_sdp_string(sdp).map_err(|_| "bad")?;
        let recent = || now_ms().saturating_sub(self.last_packet.load(Relaxed)) < SILENT_MS;
        self.session.lock().map_err(|_| "off")?.check(from, recent())?;
        let mut sockets = lan_sockets();
        let public = turn.into_iter().flat_map(Turn::servers).find_map(|server| public_address(server, &mut sockets));
        // Full ICE: a laptop elsewhere needs this PC to send checks through both routers too.
        let mut rtc = RtcConfig::new()
            .clear_codecs()
            .enable_h264(true)
            .enable_vp8(true)
            .enable_opus(true, false)
            .build(Instant::now());
        let mut offered = false;
        for socket in &sockets {
            if let Some(candidate) = socket.local_addr().ok().and_then(|a| Candidate::host(a, "udp").ok()) {
                offered |= rtc.add_local_candidate(candidate).is_some();
            }
        }
        if let Some((public, local)) = public.filter(|(public, local)| public != local) {
            Candidate::server_reflexive(public, local, "udp").ok().and_then(|c| rtc.add_local_candidate(c));
        }
        if !offered {
            return Err("off");
        }
        let answer = rtc.sdp_api().accept_offer(offer).map_err(|_| "bad")?;
        let mut session = self.session.lock().map_err(|_| "off")?;
        // The operator may have disconnected this page while we waited for its address.
        session.check(from, recent())?;
        // Keep the previous owner's name until the replacement has a receiver.
        let before = session.current.as_ref();
        if let Some((old, _)) = before {
            old.store(true, Relaxed);
        }
        let id = self.finish(before.is_some_and(|(_, page)| from.is_empty() || page != from));
        let stop = Arc::new(AtomicBool::new(false));
        self.state.store(pb::LaptopState::Connecting as u32, Relaxed);
        let running = stop.clone();
        std::thread::Builder::new()
            .name("laptop".into())
            .spawn(move || { crate::system::live_thread(); receive(rtc, sockets, running, id) })
            .map_err(|_| {
                self.state.store(pb::LaptopState::Waiting as u32, Relaxed);
                "off"
            })?;
        session.current = Some((stop, from.to_owned()));
        Ok(answer.to_sdp_string())
    }

    /// Ends the connection. That share's page stops trying; the speaker can share again.
    pub fn disconnect(&self) {
        let mut session = self.session.lock().unwrap_or_else(|e| e.into_inner());
        if let Some((stop, page)) = session.current.take() {
            stop.store(true, Relaxed);
            session.dismissed = page;
        }
        self.lost.store(0, Relaxed);
        self.finish(true);
        self.last_packet.store(0, Relaxed);
    }

    /// The current connection is over. Its threads stop at once: a picture still in the decoder
    /// neither shows nor counts as connected. `ended`: so is its share, and no view opens with its
    /// picture again. Gives the next connection's number.
    fn finish(&self, ended: bool) -> u64 {
        let pictures = self.pictures.lock();
        self.state.store(pb::LaptopState::Waiting as u32, Relaxed);
        let next = self.current.fetch_add(1, Relaxed) + 1;
        if ended {
            // Keep the last rendered picture on the screens. Only a new take can put the
            // next speaker there, even on the same card. Delayed opens keep their old number.
            let mut sound = self.sound.lock().unwrap_or_else(|e| e.into_inner());
            self.share.fetch_add(1, Relaxed);
            self.on_air.store(false, Relaxed);
            self.last_sound.store(0, Relaxed);
            *sound = None;
            let mut pictures = pictures.unwrap_or_else(|e| e.into_inner());
            pictures.views.clear();
            pictures.last = None;
        }
        next
    }

    /// The current share has sent a picture, also while its laptop is connecting again.
    pub fn showing(&self) -> bool {
        self.status().state != pb::LaptopState::Waiting as i32 && self.pictures.lock().is_ok_and(|p| p.last.is_some())
    }

    /// A view of the picture for the renderer (videos.rs). It starts with the share's last picture,
    /// and is empty until one arrives.
    pub fn video_source(&self) -> VideoSource {
        self.view(self.share())
    }

    pub(crate) fn view(&self, share: u64) -> VideoSource {
        let (tx, rx) = sync_channel(2);
        let showing = self.showing();
        if let Ok(mut pictures) = self.pictures.lock() && self.share() == share {
            if let Some(last) = pictures.last.as_ref().filter(|_| showing) {
                let _ = tx.try_send(last.clone());
            }
            pictures.views.push(tx);
        }
        VideoSource::live(rx, SIZE, "the speaker's laptop".into())
    }

    /// The sound for the mixer (sound.rs). It replaces an earlier one, so a new take never starts
    /// with sound that waited while the card was off air.
    pub fn sound_source(&self) -> audio::Source {
        self.audio(self.share())
    }

    pub(crate) fn audio(&self, share: u64) -> audio::Source {
        let (source, live) = audio::Source::live(2, 48_000, SOUND_AHEAD);
        if let Ok(mut sound) = self.sound.lock() && self.share() == share {
            *sound = Some(live);
        }
        source
    }

    fn mine(&self, id: u64) -> bool {
        self.current.load(Relaxed) == id
    }

    /// Hands one picture of connection `id` to every view. A view that is busy drawing misses it; a
    /// closed one is dropped. `size` is the laptop's own (width << 16 | height).
    fn show(&self, id: u64, size: u32, frame: Frame) {
        let Ok(mut pictures) = self.pictures.lock() else { return };
        if !self.mine(id) {
            return; // the share ended while this picture was decoding
        }
        self.size.store(size, Relaxed);
        self.state.store(pb::LaptopState::Connected as u32, Relaxed);
        pictures.views.retain(|tx| !matches!(tx.try_send(frame.clone()), Err(TrySendError::Disconnected(_))));
        pictures.last = Some(frame);
    }
}

/// One UDP socket on each IPv4 address of this PC except loopback and link-local. The laptop
/// tries them all and keeps the first that answers.
pub(crate) fn lan_sockets() -> Vec<UdpSocket> {
    let Ok(interfaces) = if_addrs::get_if_addrs() else { return Vec::new() };
    interfaces
        .iter()
        .filter_map(|i| match i.ip() {
            IpAddr::V4(ip) if !ip.is_loopback() && !ip.is_link_local() && !ip.is_unspecified() => {
                UdpSocket::bind((ip, 0)).ok()
            }
            _ => None,
        })
        .take(8)
        .collect()
}

/// This PC's public address as the STUN server sees it, and the LAN socket address behind it. The
/// request goes from the socket that routes to the server, bound now when no LAN socket does.
pub(crate) fn public_address(server: SocketAddr, sockets: &mut Vec<UdpSocket>) -> Option<(SocketAddr, SocketAddr)> {
    let probe = UdpSocket::bind((Ipv4Addr::UNSPECIFIED, 0)).ok()?;
    probe.connect(server).ok()?;
    let ip = probe.local_addr().ok()?.ip();
    let socket = match sockets.iter().position(|s| s.local_addr().is_ok_and(|a| a.ip() == ip)) {
        Some(index) => &sockets[index],
        None => {
            sockets.push(UdpSocket::bind((ip, 0)).ok()?);
            sockets.last()?
        }
    };
    let local = socket.local_addr().ok()?;
    let mut request = [0u8; 20]; // a binding request without attributes
    request[1] = 1;
    request[4..8].copy_from_slice(&MAGIC.to_be_bytes());
    getrandom::fill(&mut request[8..]).ok()?;
    let mut buf = [0u8; 576];
    // Sent again after 0.1 and 0.3 s: the server is a few milliseconds away.
    for wait in [100, 200, 300].map(Duration::from_millis) {
        socket.send_to(&request, server).ok()?;
        let until = Instant::now() + wait;
        while let Some(left) = until.checked_duration_since(Instant::now()).filter(|d| !d.is_zero()) {
            socket.set_read_timeout(Some(left)).ok()?;
            match socket.recv_from(&mut buf) {
                Ok((n, from)) if from == server => {
                    if let Some(public) = binding_reply(&buf[..n], &request[8..]) {
                        return Some((public, local));
                    }
                }
                Ok(_) => {}
                Err(_) => break, // the wait is over, or the server's port is closed
            }
        }
    }
    None
}

/// The XOR-MAPPED-ADDRESS (IPv4) in a binding success response to the request `id`.
fn binding_reply(data: &[u8], id: &[u8]) -> Option<SocketAddr> {
    if data.len() < 20 || data[..2] != [1, 1] || data[4..8] != MAGIC.to_be_bytes() || &data[8..20] != id {
        return None;
    }
    let end = data.len().min(20 + usize::from(u16::from_be_bytes([data[2], data[3]])));
    let mut at = 20;
    while at + 4 <= end {
        let kind = u16::from_be_bytes([data[at], data[at + 1]]);
        let len = usize::from(u16::from_be_bytes([data[at + 2], data[at + 3]]));
        let value = data.get(at + 4..at + 4 + len)?;
        if kind == 0x0020 && len == 8 && value[1] == 1 {
            let port = u16::from_be_bytes([value[2], value[3]]) ^ (MAGIC >> 16) as u16;
            let ip = u32::from_be_bytes([value[4], value[5], value[6], value[7]]) ^ MAGIC;
            return Some(SocketAddr::from((Ipv4Addr::from(ip), port)));
        }
        at += 4 + len.div_ceil(4) * 4;
    }
    None
}

pub(crate) struct Datagram {
    pub data: Vec<u8>,
    pub source: SocketAddr,
    pub destination: SocketAddr,
}

/// A thread for each socket hands on what arrives, until `stop`.
pub(crate) fn listen<T: Send + 'static>(sockets: &[Arc<UdpSocket>], stop: &Arc<AtomicBool>, to: &std::sync::mpsc::Sender<T>, wrap: fn(Datagram) -> T) {
    for socket in sockets {
        let (socket, to, stop) = (socket.clone(), to.clone(), stop.clone());
        let _ = std::thread::Builder::new().name("laptop socket".into()).spawn(move || {
            crate::system::live_thread();
            let Ok(destination) = socket.local_addr() else { return };
            let _ = socket.set_read_timeout(Some(Duration::from_millis(250)));
            let mut buf = vec![0u8; 2048];
            while !stop.load(Relaxed) {
                match socket.recv_from(&mut buf) {
                    Ok((n, source)) => {
                        if to.send(wrap(Datagram { data: buf[..n].to_vec(), source, destination })).is_err() {
                            return;
                        }
                    }
                    // Windows reports an earlier ICMP "port unreachable" on the next receive.
                    Err(e) if matches!(e.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut | ErrorKind::ConnectionReset | ErrorKind::Interrupted) => {}
                    Err(_) => return,
                }
            }
        });
    }
}

struct Picture {
    data: Arc<[u8]>,
    h264: bool,
}

/// One laptop connection: the sockets' datagrams through str0m, pictures and sound to their decoders.
fn receive(mut rtc: Rtc, sockets: Vec<UdpSocket>, stop: Arc<AtomicBool>, id: u64) {
    let laptop = input();
    let sockets: Vec<Arc<UdpSocket>> = sockets.into_iter().map(Arc::new).collect();
    let (datagrams, incoming) = channel::<Datagram>();
    listen(&sockets, &stop, &datagrams, |d| d);
    drop(datagrams);
    let backlog = Arc::new(AtomicUsize::new(0));
    let (pictures, picture_queue) = channel::<Picture>();
    let waiting = backlog.clone();
    let _ = std::thread::Builder::new().name("laptop picture".into()).spawn(move || {
        crate::system::live_thread();
        decode_pictures(picture_queue, waiting, id)
    });
    let (sounds, sound_queue) = channel::<Arc<[u8]>>();
    let _ = std::thread::Builder::new().name("laptop sound".into()).spawn(move || {
        crate::system::live_thread();
        decode_sound(sound_queue, id)
    });
    let (mut video, mut sound): (Option<Mid>, Option<Mid>) = (None, None);
    let (mut waiting_key, mut asked): (bool, Option<Instant>) = (true, None);
    // The page's "air" channel and what it last heard.
    let (mut air, mut told): (Option<ChannelId>, Option<bool>) = (None, None);
    let mut heard = now_ms();
    let transmit = |t: str0m::net::Transmit| {
        if let Some(socket) = sockets.iter().find(|s| s.local_addr().ok() == Some(t.source)) {
            let _ = socket.send_to(&t.contents, t.destination);
        }
    };
    // Checks may still find a path after ICE reports none; a path lost after it worked is the end.
    let (mut joined, mut bye) = (false, false);
    while !stop.load(Relaxed) && now_ms().saturating_sub(heard) < GONE_MS {
        let on = laptop.on_air.load(Relaxed);
        if let Some(mut channel) = air.filter(|_| told != Some(on)).and_then(|c| rtc.channel(c)) {
            if channel.write(false, if on { "on" } else { "off" }.as_bytes()).unwrap_or(false) {
                told = Some(on);
            }
        }
        let timeout = match rtc.poll_output() {
            Ok(Output::Timeout(t)) => t,
            Ok(Output::Transmit(t)) => {
                transmit(t);
                continue;
            }
            Ok(Output::Event(event)) => {
                match event {
                    Event::IceConnectionStateChange(IceConnectionState::Connected | IceConnectionState::Completed) => joined = true,
                    Event::IceConnectionStateChange(IceConnectionState::Disconnected) if joined => break,
                    Event::MediaAdded(m) if m.kind == MediaKind::Video => video = Some(m.mid),
                    Event::MediaAdded(m) if m.kind == MediaKind::Audio => sound = Some(m.mid),
                    Event::ChannelOpen(channel, label) if label == "air" => (air, told) = (Some(channel), None),
                    Event::ChannelClose(channel) if air == Some(channel) => air = None,
                    // The speaker stopped sharing: no need to wait for the laptop to come back.
                    Event::ChannelData(d) if Some(d.id) == air && d.data == b"bye" => {
                        bye = true;
                        break;
                    }
                    Event::MediaData(d) if Some(d.mid) == video => {
                        if d.is_keyframe() {
                            waiting_key = false;
                        } else if !d.contiguous || backlog.load(Relaxed) > BACKLOG {
                            // A lost packet or a decoder that fell behind: skip to a fresh keyframe.
                            waiting_key = true;
                        }
                        if waiting_key && asked.is_none_or(|t| t.elapsed() >= Duration::from_millis(500)) {
                            if let Some(mut writer) = video.and_then(|m| rtc.writer(m)) {
                                let _ = writer.request_keyframe(None, KeyframeRequestKind::Pli);
                            }
                            asked = Some(Instant::now());
                        }
                        if !waiting_key {
                            backlog.fetch_add(1, Relaxed);
                            let h264 = d.params.spec().codec == Codec::H264;
                            if pictures.send(Picture { data: d.data, h264 }).is_err() {
                                break;
                            }
                        }
                    }
                    Event::MediaData(d) if Some(d.mid) == sound => {
                        if laptop.mine(id) {
                            laptop.last_sound.store(now_ms().max(1), Relaxed);
                        }
                        let _ = sounds.send(d.data);
                    }
                    _ => {}
                }
                continue;
            }
            Err(_) => break,
        };
        // Due work first: while pictures keep arriving the queue is never empty, and str0m sends its
        // feedback (requests for lost packets and keyframes, bandwidth reports) only on a timeout.
        if timeout <= Instant::now() {
            if rtc.handle_input(Input::Timeout(Instant::now())).is_err() {
                break;
            }
            continue;
        }
        // Wake at least four times a second to notice a disconnect from the operator.
        let wait = timeout.saturating_duration_since(Instant::now()).min(Duration::from_millis(250));
        let d = match incoming.recv_timeout(wait) {
            Ok(d) => d,
            Err(RecvTimeoutError::Timeout) => {
                if rtc.handle_input(Input::Timeout(Instant::now())).is_err() {
                    break;
                }
                continue;
            }
            Err(RecvTimeoutError::Disconnected) => break,
        };
        // Any packet from the laptop counts: a still screen sends no pictures, but RTCP and
        // consent checks keep coming every second or so.
        heard = now_ms();
        if laptop.mine(id) {
            laptop.last_packet.store(heard, Relaxed);
        }
        let Ok(contents) = d.data.as_slice().try_into() else { continue }; // not STUN, DTLS or RTP
        let input = Input::Receive(Instant::now(), Receive { proto: Protocol::Udp, source: d.source, destination: d.destination, contents });
        if rtc.handle_input(input).is_err() {
            break;
        }
    }
    // Tell the page at once. If the last datagram is lost its reconnect still gets "ended".
    if stop.load(Relaxed) && let Some(mut channel) = air.and_then(|c| rtc.channel(c))
        && channel.write(false, b"bye").unwrap_or(false) {
        while let Ok(output) = rtc.poll_output() {
            match output {
                Output::Timeout(_) => break,
                Output::Event(_) => continue,
                Output::Transmit(t) => transmit(t),
            }
        }
    }
    stop.store(true, Relaxed);
    // Held, so this clean-up cannot end the connection of a laptop that connects now.
    let mut session = laptop.session.lock().unwrap_or_else(|e| e.into_inner());
    if laptop.mine(id) {
        // A try that never showed leaves the time of the drop it follows.
        if bye {
            session.current = None;
            laptop.lost.store(0, Relaxed);
        } else if laptop.state.load(Relaxed) == pb::LaptopState::Connected as u32 {
            laptop.lost.store(now_ms().max(1), Relaxed); // 0 means no drop
        }
        laptop.finish(bye);
    }
}

/// Decodes as a live input must: low delay and no frame threads (each one holds a picture back).
fn decode_pictures(queue: Receiver<Picture>, backlog: Arc<AtomicUsize>, id: u64) {
    let laptop = input();
    let mut decoder: Option<(bool, ff::decoder::Video)> = None;
    let mut decoded = ff::frame::Video::empty();
    let mut fit = Fit::default();
    let (mut counted, mut second) = (0u32, Instant::now());
    while laptop.mine(id) {
        match queue.recv_timeout(Duration::from_millis(500)) {
            Ok(p) => {
                backlog.fetch_sub(1, Relaxed);
                if decoder.as_ref().is_none_or(|(h264, _)| *h264 != p.h264) {
                    decoder = open_decoder(p.h264).map(|d| (p.h264, d));
                }
                let Some((_, d)) = decoder.as_mut() else { return };
                if d.send_packet(&ff::Packet::copy(&p.data)).is_ok() {
                    while d.receive_frame(&mut decoded).is_ok() {
                        if let Some(frame) = fit.picture(&decoded) {
                            laptop.show(id, decoded.width() << 16 | decoded.height(), frame);
                            counted += 1;
                        }
                    }
                }
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return,
        }
        let elapsed = second.elapsed().as_secs_f32();
        if elapsed >= 1.0 {
            laptop.fps.store((counted as f32 / elapsed).to_bits(), Relaxed);
            (counted, second) = (0, Instant::now());
        }
    }
}

fn open_decoder(h264: bool) -> Option<ff::decoder::Video> {
    ff::init().ok()?;
    let codec = ff::decoder::find(if h264 { ff::codec::Id::H264 } else { ff::codec::Id::VP8 })?;
    let mut context = ff::codec::context::Context::new_with_codec(codec);
    context.set_flags(ff::codec::Flags::LOW_DELAY);
    context.set_threading(ff::codec::threading::Config {
        kind: ff::codec::threading::Type::Slice,
        count: 4,
        ..Default::default()
    });
    context.decoder().video().map_err(|e| eprintln!("laptop decoder: {e}")).ok()
}

/// Scales a decoded picture into the middle of a black 1920x1080 NV12 picture.
#[derive(Default)]
struct Fit {
    scaler: Option<((ff::format::Pixel, u32, u32), ff::software::scaling::Context, (u32, u32))>,
    scaled: Option<ff::frame::Video>,
}

impl Fit {
    fn picture(&mut self, decoded: &ff::frame::Video) -> Option<Frame> {
        let (w, h, format) = (decoded.width(), decoded.height(), decoded.format());
        if w == 0 || h == 0 {
            return None;
        }
        let key = (format, w, h);
        if self.scaler.as_ref().is_none_or(|s| s.0 != key) {
            let (fw, fh) = fitted((w, h));
            let context = ff::software::scaling::Context::get(
                format, w, h, ff::format::Pixel::NV12, fw, fh, ff::software::scaling::Flags::BILINEAR,
            )
            .map_err(|e| eprintln!("laptop scaler: {e}"))
            .ok()?;
            self.scaler = Some((key, context, (fw, fh)));
            self.scaled = Some(ff::frame::Video::empty());
        }
        let (_, context, (fw, fh)) = self.scaler.as_mut()?;
        let scaled = self.scaled.as_mut()?;
        context.run(decoded, scaled).ok()?;
        // swscale turns a YUVJ (full range) format into limited NV12, but keeps the values of a
        // frame that is only tagged full range.
        let yuvj = matches!(format, ff::format::Pixel::YUVJ420P | ff::format::Pixel::YUVJ422P | ff::format::Pixel::YUVJ444P);
        let full_range = decoded.color_range() == ff::color::Range::JPEG && !yuvj;
        // Chrome converts the screen to YUV with the BT.601 matrix and seldom tags the stream.
        let bt601 = decoded.color_space() != ff::color::Space::BT709;
        let (width, height) = (SIZE.0 as usize, SIZE.1 as usize);
        let (fw, fh) = (*fw as usize, *fh as usize);
        let mut y = vec![if full_range { 0 } else { 16 }; width * height];
        let mut uv = vec![128u8; width * height / 2];
        let (x0, y0) = (((width - fw) / 2) & !1, ((height - fh) / 2) & !1);
        let (luma, stride) = (scaled.data(0), scaled.stride(0));
        for row in 0..fh {
            y[(y0 + row) * width + x0..][..fw].copy_from_slice(&luma[row * stride..][..fw]);
        }
        let (chroma, stride) = (scaled.data(1), scaled.stride(1));
        for row in 0..fh / 2 {
            uv[(y0 / 2 + row) * width + x0..][..fw].copy_from_slice(&chroma[row * stride..][..fw]);
        }
        Some(Frame { width: SIZE.0, height: SIZE.1, pixels: Pixels::Nv12 { y, uv }, time: 0.0, bt601, full_range })
    }
}

/// The largest even-sized box of the picture's shape inside SIZE.
fn fitted((w, h): (u32, u32)) -> (u32, u32) {
    let (bw, bh) = (u64::from(SIZE.0), u64::from(SIZE.1));
    let (w, h) = (u64::from(w), u64::from(h));
    let (fw, fh) = if w * bh >= h * bw { (bw, h * bw / w) } else { (w * bh / h, bh) };
    ((fw as u32 & !1).max(2), (fh as u32 & !1).max(2))
}

fn decode_sound(queue: Receiver<Arc<[u8]>>, id: u64) {
    let laptop = input();
    let mut opus = match audio::source::OpusLive::new(SOUND_AHEAD) {
        Ok(opus) => opus,
        Err(e) => {
            eprintln!("laptop sound: {e}");
            return;
        }
    };
    for packet in queue {
        let Ok(mut sound) = laptop.sound.lock() else { return };
        if !laptop.mine(id) {
            return;
        }
        if sound.as_ref().is_some_and(|live| live.abandoned()) {
            *sound = None;
        }
        opus.decode(&packet, sound.as_mut());
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn pictures_keep_their_shape_inside_the_frame() {
        assert_eq!(super::fitted((1920, 1080)), (1920, 1080));
        assert_eq!(super::fitted((1280, 720)), (1920, 1080));
        assert_eq!(super::fitted((1920, 1200)), (1728, 1080)); // a 16:10 laptop
        assert_eq!(super::fitted((1024, 768)), (1440, 1080));
        assert_eq!(super::fitted((3440, 1440)), (1920, 802)); // an ultrawide screen
    }

    #[test]
    fn the_booth_asks_each_turn_server_over_udp_in_order() {
        let turn = |urls: &[&str]| super::Turn { urls: urls.iter().map(|u| u.to_string()).collect() };
        let servers = |urls: &[&str]| turn(urls).servers().map(|a| a.to_string()).collect::<Vec<_>>();
        assert_eq!(servers(&["turn:203.0.113.7?transport=tcp", "turn:203.0.113.7:3479?transport=udp", "turn:198.51.100.9"]),
            ["203.0.113.7:3479", "198.51.100.9:3478"]);
        assert!(servers(&["turns:203.0.113.7:443?transport=tcp", "stun:203.0.113.7"]).is_empty());
    }

    #[test]
    fn the_public_address_comes_from_the_matching_binding_reply() {
        let id = [7u8; 12];
        // 203.0.113.7:54321 behind a SOFTWARE attribute, as coturn sends it.
        let mut reply = vec![1, 1, 0, 20, 0x21, 0x12, 0xA4, 0x42];
        reply.extend(id);
        reply.extend([0x80, 0x22, 0, 4, b'l', b'a', b'b', 0]);
        let port = (54321u16 ^ 0x2112).to_be_bytes();
        let ip = (u32::from_be_bytes([203, 0, 113, 7]) ^ super::MAGIC).to_be_bytes();
        reply.extend([0, 0x20, 0, 8, 0, 1, port[0], port[1], ip[0], ip[1], ip[2], ip[3]]);
        assert_eq!(super::binding_reply(&reply, &id), Some("203.0.113.7:54321".parse().unwrap()));
        assert_eq!(super::binding_reply(&reply, &[8u8; 12]), None, "an answer to another request");
        assert_eq!(super::binding_reply(&reply[..30], &id), None, "cut short");
    }

    /// The tests that use the one laptop of this program take turns.
    static INPUT: super::Mutex<()> = super::Mutex::new(());

    fn picture(time: f64) -> super::Frame {
        let (w, h) = super::SIZE;
        super::Frame {
            width: w, height: h, time, bt601: false, full_range: false,
            pixels: super::Pixels::Nv12 { y: vec![90; (w * h) as usize], uv: vec![128; (w * h / 2) as usize] },
        }
    }

    #[test]
    fn a_view_opened_later_has_the_last_picture_until_the_share_ends() {
        let laptop = super::Laptop::default();
        let shown = || laptop.video_source().prime().map(|f| f.time);
        let state = || laptop.status().state();
        let first = laptop.finish(true);
        assert_eq!(shown(), None, "nothing came yet");
        laptop.last_packet.store(super::now_ms(), super::Relaxed);
        laptop.show(first, 0, picture(1.));
        assert_eq!((state(), shown()), (super::pb::LaptopState::Connected, Some(1.)), "a still screen sends no second picture");
        // the laptop's network drops and its page connects again
        laptop.lost.store(super::now_ms().max(1), super::Relaxed);
        let second = laptop.finish(false);
        laptop.show(first, 0, picture(2.)); // it was still in the old decoder
        assert_eq!((state(), shown()), (super::pb::LaptopState::Connecting, Some(1.)));
        laptop.show(second, 0, picture(3.));
        assert_eq!((state(), shown()), (super::pb::LaptopState::Connected, Some(3.)));
        laptop.disconnect();
        laptop.show(second, 0, picture(4.));
        assert_eq!((state(), shown()), (super::pb::LaptopState::Waiting, None), "the next speaker's card starts empty");
    }

    #[test]
    fn a_new_share_does_not_take_the_previous_speakers_picture_or_sound() {
        let laptop = super::Laptop::default();
        let old = laptop.share();
        let mut screen = laptop.view(old);
        let mut mixer = laptop.audio(old);
        let first = laptop.finish(false);
        laptop.last_packet.store(super::now_ms(), super::Relaxed);
        laptop.show(first, 0, picture(1.));
        assert_eq!(screen.prime().unwrap().time, 1.);
        screen.frame_at(0.);
        assert!(!laptop.status().sound);
        let resumed = laptop.finish(false);
        laptop.show(resumed, 0, picture(2.));
        assert_eq!(screen.frame_at(2.).unwrap().time, 2., "the same page recovered");
        assert_eq!(laptop.share(), old);

        laptop.disconnect();
        let new = laptop.share();
        assert_ne!(new, old);
        let mut preview = laptop.view(new);
        let mut new_audio = laptop.audio(new);
        // The opener of an older take may finish after the new one.
        let mut late = laptop.view(old);
        let mut late_audio = laptop.audio(old);
        let next = laptop.finish(false);
        laptop.show(next, 0, picture(3.));
        assert!(screen.frame_at(3.).is_none());
        assert!(late.prime().is_none());
        assert_eq!(preview.prime().unwrap().time, 3.);
        for source in [&mut mixer, &mut new_audio, &mut late_audio] {
            let mut silence = vec![0.0; super::SOUND_AHEAD * 2];
            assert_eq!(source.read(&mut silence), super::SOUND_AHEAD);
            assert!(silence.iter().all(|&sample| sample == 0.0));
        }
        laptop.sound.lock().unwrap().as_mut().unwrap().push(&[0.25, 0.50]);
        let mut out = [0.0; 2];
        assert_eq!(mixer.read(&mut out), 0);
        assert_eq!(late_audio.read(&mut out), 0);
        assert_eq!(new_audio.read(&mut out), 1);
        assert_eq!(out, [0.25, 0.50]);
    }

    #[test]
    fn a_disconnect_also_cancels_a_reconnect_still_waiting_for_an_address() {
        let laptop = super::Laptop::default();
        let stop = super::Arc::new(super::AtomicBool::new(false));
        laptop.session.lock().unwrap().current = Some((stop.clone(), "first".into()));
        let check = |from| laptop.session.lock().unwrap().check(from, true);
        assert_eq!(check("first"), Ok(()));
        assert_eq!(check("second"), Err("busy"));
        laptop.disconnect();
        assert!(stop.load(super::Relaxed));
        assert_eq!(check("first"), Err("ended"));
        assert_eq!(check("second"), Ok(()));
    }

    #[test]
    fn the_card_shows_the_laptop_before_its_take_and_starts_no_clip() {
        use crate::show::{Cache, Show, frame, frame_ahead};
        use engine::model::{Element, Group, Library, Presentation, Screen, Slide};
        let clip = std::env::temp_dir().join(format!("mp-ahead-{}.mp4", std::process::id()));
        let made = std::process::Command::new("ffmpeg")
            .args(["-v", "error", "-f", "lavfi", "-i", "testsrc2=s=64x36:r=30", "-frames:v", "8", "-pix_fmt", "yuv420p", "-y"])
            .arg(&clip).status().unwrap();
        assert!(made.success());
        let _turn = INPUT.lock();
        let laptop = super::input();
        laptop.show(laptop.finish(true), 0, picture(0.));
        let screen = Screen { id: "led".into(), width: 480, height: 270, ..Default::default() };
        let lib = Library { screens: vec![screen.clone()], ..Default::default() };
        let live = Show::new(&lib, Default::default(), 1);
        let mut r = renderer::Renderer::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut cache = Cache::default();
        let mut ahead = |path: &str| {
            let video = Element::Video { name: String::new(), path: path.into(), opacity: 1., rect: [0., 0., 1920., 1080.], looping: false };
            let slide = Slide { id: path.into(), enabled: true, size: [1920., 1080.], elements: vec![video], ..Default::default() };
            let group = Group { slides: vec![slide], ..Default::default() };
            let mut next = Show::new(&lib, super::Arc::new(Presentation { groups: vec![group], ..Default::default() }), 1);
            next.go(0, 0.);
            // it opens on a thread of its own
            for _ in 0..500 {
                cache.poll_videos(&mut r);
                if !frame(&next, &screen, 1., 30., &mut cache, &mut r).media.is_empty() {
                    return frame_ahead(Some(&next), &live, &screen, 1., 30., &mut cache, &mut r).media.len();
                }
                std::thread::sleep(super::Duration::from_millis(10));
            }
            panic!("{path} did not open")
        };
        assert_eq!(ahead(&laptop.path()), 1);
        assert_eq!(ahead(&clip.to_string_lossy()), 0, "a clip starts from its beginning when it goes live");
        std::fs::remove_file(clip).unwrap();
        laptop.disconnect();
    }

    #[test]
    fn the_screens_stay_as_they_were_until_the_laptop_sends_a_picture() {
        use crate::cue::{Command, Cue};
        use crate::show::{Cache, Layer, frame};
        use engine::model::{
            Element, Group, Library, Look, PlaylistItem, PlaylistNode, Presentation, Screen, ScreenLook, Slide, TextBox,
        };
        let _turn = INPUT.lock();
        let laptop = super::input();
        laptop.disconnect();
        let wall = std::env::temp_dir().join(format!("mp-wall-{}.png", std::process::id()));
        image::RgbaImage::from_pixel(16, 9, image::Rgba([40, 20, 160, 255])).save(&wall).unwrap();

        // A song has a design and a background of its own on each screen. A full picture has none.
        let size = [1920., 1080.];
        let text = |text: &str, top| Element::Text(TextBox {
            name: "Content".into(), text: text.into(), rect: [100., top, 1720., 200.], size: 80., color: [1.; 4], ..Default::default()
        });
        let row = |screen: &str, top: Option<f32>| ScreenLook {
            screen_id: screen.into(), foreground: true, background: true,
            template: top.map(|top| Slide { id: format!("{screen}-words"), size, elements: vec![text("", top)], ..Default::default() }),
            ..Default::default()
        };
        let look = |name: &str, tops: [Option<f32>; 2]| Look {
            id: name.into(), name: name.into(), screens: vec![row("led", tops[0]), row("cast", tops[1])], ..Default::default()
        };
        let words = Slide { id: "words".into(), enabled: true, size, elements: vec![text("Kudus, kudus", 60.)], ..Default::default() };
        let lib = Library {
            screens: ["led", "cast"].map(|id| Screen { id: id.into(), width: 480, height: 270, alpha: id == "cast", ..Default::default() }).into(),
            looks: vec![look("Lirik", [Some(400.), Some(800.)]), look("Pengumuman", [None, None])],
            presentations: vec![Presentation {
                id: "song".into(), library: "Song".into(), groups: vec![Group { slides: vec![words], ..Default::default() }], ..Default::default()
            }],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                items: vec![
                    PlaylistItem::Presentation {
                        name: "song".into(), presentation_id: Some("song".into()), path: String::new(), arrangement: None, group_order: vec![],
                        background_path: Some(wall.to_string_lossy().into_owned()),
                        display_preset_id: None, display_override: None, timing: None, slide_range: None,
                    },
                    PlaylistItem::Laptop { name: "Speaker's laptop".into() },
                ],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        let mut r = renderer::Renderer::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut cache = Cache::default();
        let mut screens = |cue: &Cue, now: f64| {
            // the laptop's view opens on a thread of its own
            for _ in 0..20 {
                cache.video_end(&cue.show, &mut r);
                for screen in &lib.screens {
                    frame(&cue.show, screen, now, 30., &mut cache, &mut r);
                }
                cache.finish_media(&mut r);
                cache.poll_videos(&mut r);
                std::thread::sleep(super::Duration::from_millis(5));
            }
            r.update(now);
            lib.screens.iter().map(|s| {
                let f = frame(&cue.show, s, now, 30., &mut cache, &mut r);
                (f.media.len(), f.background, f.drawn(&r))
            }).collect::<Vec<_>>()
        };
        let black = |shown: &[(usize, Option<renderer::Fill>, Option<crate::show::Drawn>)]| shown[0].1 == Some(renderer::Fill::Color([0., 0., 0., 1.]));
        let guest = Command::GoItem { index: 1 };

        cue.apply(Command::GoItem { index: 0 }, 1.).unwrap();
        let song = screens(&cue, 5.);
        assert!(!black(&song) && song.iter().all(|s| s.2.is_some()));
        for now in [6., 8.] {
            cue.apply(guest.clone(), now).unwrap();
            assert!(screens(&cue, now) == song, "the take at {now} changes nothing while no picture is there");
            assert!(screens(&cue, now + 1.) == song);
        }
        cue.apply(Command::Clear(Layer::Background), 10.).unwrap();
        let cleared = screens(&cue, 10.);
        assert!(black(&cleared) && cleared.iter().all(|s| s.0 == 0 && s.2.is_some()), "F3 still clears the background");

        laptop.show(laptop.finish(false), 0, picture(0.));
        assert!(screens(&cue, 11.).iter().all(|s| s.0 == 1), "the first picture shows the laptop");
        laptop.disconnect();
        cue.apply(guest.clone(), 12.).unwrap();
        assert!(screens(&cue, 12.).iter().all(|s| s.0 == 1), "its last picture stays on screen");
        cue.apply(Command::Clear(Layer::Slide), 13.).unwrap();
        screens(&cue, 14.);
        cue.apply(guest, 15.).unwrap();
        assert!(screens(&cue, 15.).iter().all(|s| s.0 == 0), "a share that has ended does not come back");
        std::fs::remove_file(wall).unwrap();
    }

    #[test]
    fn music_plays_until_the_laptop_shows_a_picture() {
        use crate::sound::{Sound, Want};
        let tone = std::env::temp_dir().join(format!("mp-tone-{}.wav", std::process::id()));
        let made = std::process::Command::new("ffmpeg")
            .args(["-v", "error", "-f", "lavfi", "-i", "sine=f=440:d=3", "-y"]).arg(&tone).status().unwrap();
        assert!(made.success());
        let _turn = INPUT.lock();
        let laptop = super::input();
        laptop.disconnect();
        let mut r = renderer::Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let view = r.add_video(laptop.video_source()).0;
        let mut engine = audio::Engine::new((30, 1));
        let out = engine.add_output(2);
        let mut sound = Sound::new(engine, vec![audio::Route::to(out)], 30.);
        let want = |key: &str, path: String, video| Want { key: key.into(), path, looping: false, video, playlist: None, playback: Default::default() };
        let wants = [want("track:0", tone.to_string_lossy().into_owned(), None), want("slide:guest", laptop.path(), Some(view))];
        let mut paused = |r: &renderer::Renderer, now: f64| {
            // both sounds open on a thread of their own
            for _ in 0..30 {
                sound.sync(&wants, r, now);
                std::thread::sleep(super::Duration::from_millis(10));
            }
            let mut segment = super::pb::SegmentState { music_active: true, ..Default::default() };
            sound.segment_status(&mut segment);
            assert!(segment.music_ready);
            segment.music_paused
        };
        assert!(!paused(&r, 1.), "the laptop is not connected");
        laptop.show(laptop.finish(false), 0, picture(0.));
        r.update(2.);
        assert!(r.video_ready(view) && paused(&r, 2.));
        laptop.disconnect();
        std::fs::remove_file(tone).unwrap();
    }

    #[test]
    fn a_bad_offer_is_refused_and_the_status_starts_waiting() {
        let _turn = INPUT.lock();
        let laptop = super::input();
        assert_eq!(laptop.offer("not an offer", "page", None), Err("bad"));
        let status = laptop.status();
        assert_eq!(status.state, api::pb::LaptopState::Waiting as i32);
        assert_eq!((status.width, status.fps), (0, 0.0));
    }
}
