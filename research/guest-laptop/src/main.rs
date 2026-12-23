//! Guest laptop bench. Serves sender.html, takes the browser's SDP offer on POST /whip, receives
//! the video with str0m (ICE-lite, host candidate only: straight from the laptop, no relay),
//! decodes every frame with FFmpeg as the booth would, and reads the time code the sender drew.
//!
//! The sender writes Date.now() (ms, low 32 bits) and a frame counter into a row of black and
//! white cells. On one machine both ends share the clock, so latency = decode end - draw time.
//! Across machines the clocks differ: measure there with a light marker instead.
//!
//! guest-bench [--ip ADDR] [--port 8099] [--seconds 30]
use std::collections::HashMap;
use std::io::{BufRead, BufReader, ErrorKind, Read, Write};
use std::net::{IpAddr, TcpListener, TcpStream, UdpSocket};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::thread;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use ffmpeg_next as ff;
use str0m::change::SdpOffer;
use str0m::media::{KeyframeRequestKind, MediaKind};
use str0m::net::{Protocol, Receive};
use str0m::{Candidate, Event, IceConnectionState, Input, Output, Rtc, RtcConfig};

const CELL: usize = 24; // cell edge in pixels; the sender uses the same grid
const BITS: usize = 48; // 32 bits of time, 16 bits of frame counter
const ORIGIN: (usize, usize) = (24, 24);

fn main() {
    let mut args = std::env::args().skip(1);
    let (mut ip, mut port, mut seconds) = (None::<IpAddr>, 8099u16, 30u64);
    while let Some(a) = args.next() {
        match a.as_str() {
            "--ip" => ip = args.next().and_then(|v| v.parse().ok()),
            "--port" => port = args.next().and_then(|v| v.parse().ok()).unwrap_or(port),
            "--seconds" => seconds = args.next().and_then(|v| v.parse().ok()).unwrap_or(seconds),
            _ => {}
        }
    }
    str0m::crypto::from_feature_flags().install_process_default();
    ff::init().expect("ffmpeg");
    ff::util::log::set_level(ff::util::log::Level::Error);
    let ip = ip.unwrap_or_else(default_ip);
    let http = TcpListener::bind(("0.0.0.0", port)).expect("bind http");
    eprintln!("open http://{ip}:{port}/ (media on UDP {ip})");
    let (stats_tx, stats_rx) = channel::<Sample>();
    thread::spawn(move || report(stats_rx, seconds));
    for stream in http.incoming().flatten() {
        let tx = stats_tx.clone();
        thread::spawn(move || {
            if let Err(e) = serve(stream, ip, tx) {
                eprintln!("http: {e}");
            }
        });
    }
}

/// The address a browser on the LAN reaches: the source of the default route.
fn default_ip() -> IpAddr {
    let s = UdpSocket::bind("0.0.0.0:0").expect("udp");
    let _ = s.connect("192.0.2.1:9"); // TEST-NET: nothing is sent
    s.local_addr().map(|a| a.ip()).unwrap_or(IpAddr::from([127, 0, 0, 1]))
}

fn serve(mut stream: TcpStream, ip: IpAddr, stats: Sender<Sample>) -> std::io::Result<()> {
    let mut reader = BufReader::new(stream.try_clone()?);
    let mut line = String::new();
    reader.read_line(&mut line)?;
    let mut parts = line.split_whitespace();
    let (method, path) = (parts.next().unwrap_or("").to_owned(), parts.next().unwrap_or("/").to_owned());
    let mut length = 0usize;
    loop {
        let mut h = String::new();
        if reader.read_line(&mut h)? == 0 || h == "\r\n" {
            break;
        }
        if let Some((k, v)) = h.split_once(':')
            && k.eq_ignore_ascii_case("content-length")
        {
            length = v.trim().parse().unwrap_or(0);
        }
    }
    let mut body = vec![0; length];
    reader.read_exact(&mut body)?;
    let body = String::from_utf8_lossy(&body).into_owned();
    let (status, kind, reply) = match (method.as_str(), path.split('?').next().unwrap_or("/")) {
        ("GET", "/") => ("200 OK", "text/html; charset=utf-8", include_str!("../sender.html").to_owned()),
        ("POST", "/whip") => match answer(&body, ip, stats) {
            Ok(sdp) => ("201 Created", "application/sdp", sdp),
            Err(e) => ("400 Bad Request", "text/plain", e),
        },
        ("POST", "/log") => {
            println!("{{\"sender\":{body}}}");
            ("204 No Content", "text/plain", String::new())
        }
        _ => ("404 Not Found", "text/plain", String::new()),
    };
    write!(
        stream,
        "HTTP/1.1 {status}\r\nContent-Type: {kind}\r\nContent-Length: {}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n{reply}",
        reply.len()
    )
}

/// Accepts one offer: a UDP socket on the LAN address, ICE-lite, and the codecs a booth decodes.
fn answer(offer: &str, ip: IpAddr, stats: Sender<Sample>) -> Result<String, String> {
    let offer = SdpOffer::from_sdp_string(offer).map_err(|e| e.to_string())?;
    let socket = UdpSocket::bind((ip, 0)).map_err(|e| e.to_string())?;
    let local = socket.local_addr().map_err(|e| e.to_string())?;
    let mut rtc = RtcConfig::new()
        .set_ice_lite(true)
        .clear_codecs()
        .enable_h264(true)
        .enable_vp8(true)
        .build(Instant::now());
    rtc.add_local_candidate(Candidate::host(local, "udp").map_err(|e| e.to_string())?)
        .ok_or("candidate refused")?;
    let answer = rtc.sdp_api().accept_offer(offer).map_err(|e| e.to_string())?;
    thread::spawn(move || {
        if let Err(e) = receive(rtc, socket, stats) {
            eprintln!("rtc: {e}");
        }
    });
    Ok(answer.to_sdp_string())
}

struct Packet {
    data: std::sync::Arc<[u8]>,
    arrived: Instant,
    keyframe: bool,
    h264: bool,
}

fn receive(mut rtc: Rtc, socket: UdpSocket, stats: Sender<Sample>) -> Result<(), String> {
    let (tx, rx) = channel::<Packet>();
    let decode_stats = stats.clone();
    thread::spawn(move || decode(rx, decode_stats));
    let local = socket.local_addr().map_err(|e| e.to_string())?;
    let mut buf = vec![0u8; 2000];
    let mut video_mid = None;
    let mut waiting_key = true;
    loop {
        let timeout = match rtc.poll_output().map_err(|e| e.to_string())? {
            Output::Timeout(t) => t,
            Output::Transmit(t) => {
                let _ = socket.send_to(&t.contents, t.destination);
                continue;
            }
            Output::Event(e) => {
                match e {
                    Event::IceConnectionStateChange(IceConnectionState::Disconnected) => return Ok(()),
                    Event::IceConnectionStateChange(s) => eprintln!("ice: {s:?}"),
                    Event::MediaAdded(m) if m.kind == MediaKind::Video => video_mid = Some(m.mid),
                    Event::MediaData(d) => {
                        let key = d.is_keyframe();
                        if !d.contiguous && !key {
                            waiting_key = true;
                            if let Some(mut w) = video_mid.and_then(|m| rtc.writer(m)) {
                                let _ = w.request_keyframe(None, KeyframeRequestKind::Pli);
                            }
                        }
                        if key {
                            waiting_key = false;
                        }
                        let _ = stats.send(Sample::Received { bytes: d.data.len(), key });
                        if !waiting_key {
                            let h264 = d.params.spec().codec == str0m::format::Codec::H264;
                            let _ = tx.send(Packet { data: d.data, arrived: d.network_time, keyframe: key, h264 });
                        }
                    }
                    _ => {}
                }
                continue;
            }
        };
        let wait = timeout.saturating_duration_since(Instant::now());
        if wait.is_zero() {
            rtc.handle_input(Input::Timeout(Instant::now())).map_err(|e| e.to_string())?;
            continue;
        }
        socket.set_read_timeout(Some(wait)).map_err(|e| e.to_string())?;
        buf.resize(2000, 0);
        let input = match socket.recv_from(&mut buf) {
            Ok((n, source)) => {
                buf.truncate(n);
                Input::Receive(
                    Instant::now(),
                    Receive {
                        proto: Protocol::Udp,
                        source,
                        destination: local,
                        contents: match buf.as_slice().try_into() { Ok(c) => c, Err(_) => continue },
                    },
                )
            }
            Err(e) if matches!(e.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut) => {
                Input::Timeout(Instant::now())
            }
            Err(e) => return Err(e.to_string()),
        };
        rtc.handle_input(input).map_err(|e| e.to_string())?;
    }
}

/// Decodes as a live input must: no frame threads (each holds a frame back) and low delay.
fn decode(rx: Receiver<Packet>, stats: Sender<Sample>) {
    let mut decoder: Option<(bool, ff::decoder::Video)> = None;
    let mut frame = ff::frame::Video::empty();
    for p in rx {
        if decoder.as_ref().is_none_or(|(h264, _)| *h264 != p.h264) {
            let id = if p.h264 { ff::codec::Id::H264 } else { ff::codec::Id::VP8 };
            let Some(codec) = ff::decoder::find(id) else { return };
            let mut context = ff::codec::context::Context::new_with_codec(codec);
            context.set_flags(ff::codec::Flags::LOW_DELAY);
            context.set_threading(ff::codec::threading::Config {
                kind: ff::codec::threading::Type::Slice,
                count: 4,
                ..Default::default()
            });
            match context.decoder().video() {
                Ok(d) => decoder = Some((p.h264, d)),
                Err(e) => {
                    eprintln!("decoder: {e}");
                    return;
                }
            }
        }
        let Some((_, d)) = decoder.as_mut() else { return };
        let started = Instant::now();
        if d.send_packet(&ff::Packet::copy(&p.data)).is_err() {
            let _ = stats.send(Sample::Broken);
            continue;
        }
        while d.receive_frame(&mut frame).is_ok() {
            let done = Instant::now();
            let now_ms = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis() as u64;
            let (stamp, counter) = read_code(&frame);
            let latency = (now_ms as u32).wrapping_sub(stamp) as i32;
            let _ = stats.send(Sample::Decoded {
                latency_ms: latency,
                network_to_shown_ms: done.duration_since(p.arrived).as_secs_f64() * 1000.0,
                decode_ms: done.duration_since(started).as_secs_f64() * 1000.0,
                counter,
                size: (frame.width(), frame.height()),
                key: p.keyframe,
            });
        }
    }
}

/// The sender's cells: one bit per cell, sampled in the middle of each on the luma plane. The
/// sender draws on a 1920-wide canvas; a scaled capture scales the grid with it.
fn read_code(frame: &ff::frame::Video) -> (u32, u16) {
    let (y, stride) = (frame.data(0), frame.stride(0));
    let scale = frame.width() as f64 / 1920.0;
    let at = |v: usize| (v as f64 * scale).round() as usize;
    let mut bits = 0u64;
    for i in 0..BITS {
        let (cx, cy) = (at(ORIGIN.0 + i * CELL + CELL / 2), at(ORIGIN.1 + CELL / 2));
        let mut sum = 0u32;
        for dy in 0..6 {
            for dx in 0..6 {
                sum += u32::from(y.get((cy - 3 + dy) * stride + cx - 3 + dx).copied().unwrap_or(0));
            }
        }
        bits = (bits << 1) | u64::from(sum / 36 > 128);
    }
    ((bits >> 16) as u32, (bits & 0xffff) as u16)
}

enum Sample {
    Received { bytes: usize, key: bool },
    Decoded { latency_ms: i32, network_to_shown_ms: f64, decode_ms: f64, counter: u16, size: (u32, u32), key: bool },
    Broken,
}

/// One JSON line a second, and a summary over the run after a 3 s warm-up.
fn report(rx: Receiver<Sample>, seconds: u64) {
    let start = Instant::now();
    let mut tick = Instant::now();
    let (mut bytes, mut frames_in, mut keys, mut broken) = (0usize, 0u32, 0u32, 0u32);
    let mut second: Vec<(i32, f64, f64)> = Vec::new();
    let mut all: Vec<(i32, f64, f64)> = Vec::new();
    let mut last_counter: Option<u16> = None;
    let (mut skipped, mut skipped_all) = (0u32, 0u32);
    let mut size = (0, 0);
    let mut first: Option<Instant> = None;
    let mut sizes: HashMap<(u32, u32), u32> = HashMap::new();
    loop {
        match rx.recv_timeout(Duration::from_millis(50)) {
            Ok(Sample::Received { bytes: b, key }) => {
                first.get_or_insert_with(Instant::now);
                bytes += b;
                frames_in += 1;
                keys += u32::from(key);
            }
            Ok(Sample::Decoded { latency_ms, network_to_shown_ms, decode_ms, counter, size: s, .. }) => {
                if let Some(l) = last_counter {
                    let gap = counter.wrapping_sub(l);
                    if gap > 1 && gap < 1000 {
                        skipped += u32::from(gap - 1);
                    }
                }
                last_counter = Some(counter);
                size = s;
                *sizes.entry(s).or_default() += 1;
                second.push((latency_ms, network_to_shown_ms, decode_ms));
            }
            Ok(Sample::Broken) => broken += 1,
            Err(std::sync::mpsc::RecvTimeoutError::Timeout) => {}
            Err(_) => return,
        }
        if tick.elapsed() >= Duration::from_secs(1) {
            tick = Instant::now();
            if frames_in > 0 || !second.is_empty() {
                let (lat, net, dec) = summary(&second);
                println!(
                    "{{\"t\":{:.0},\"in\":{frames_in},\"shown\":{},\"skipped\":{skipped},\"keys\":{keys},\"kbps\":{},\"w\":{},\"h\":{},\"latency\":{lat},\"arrival_to_decoded\":{net},\"decode\":{dec},\"broken\":{broken}}}",
                    start.elapsed().as_secs_f64(),
                    second.len(),
                    bytes * 8 / 1000,
                    size.0,
                    size.1
                );
                if first.is_some_and(|f| f.elapsed() > Duration::from_secs(3)) {
                    all.extend(second.iter().copied());
                    skipped_all += skipped;
                }
            }
            (bytes, frames_in, keys, skipped) = (0, 0, 0, 0);
            second.clear();
            if first.is_some_and(|f| f.elapsed() > Duration::from_secs(seconds + 3)) {
                let (lat, net, dec) = summary(&all);
                println!(
                    "{{\"summary\":{{\"frames\":{},\"seconds\":{seconds},\"fps\":{:.1},\"skipped\":{skipped_all},\"latency\":{lat},\"arrival_to_decoded\":{net},\"decode\":{dec},\"sizes\":\"{sizes:?}\"}}}}",
                    all.len(),
                    all.len() as f64 / seconds as f64
                );
                std::process::exit(0);
            }
        }
    }
}

fn summary(v: &[(i32, f64, f64)]) -> (String, String, String) {
    let pick = |mut x: Vec<f64>| {
        if x.is_empty() {
            return "null".to_owned();
        }
        x.sort_by(f64::total_cmp);
        let q = |p: f64| x[((x.len() - 1) as f64 * p).round() as usize];
        format!("{{\"min\":{:.1},\"median\":{:.1},\"p95\":{:.1},\"max\":{:.1}}}", x[0], q(0.5), q(0.95), x[x.len() - 1])
    };
    (
        pick(v.iter().map(|s| f64::from(s.0)).collect()),
        pick(v.iter().map(|s| s.1).collect()),
        pick(v.iter().map(|s| s.2).collect()),
    )
}
