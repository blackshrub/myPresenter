//! The speaker's laptop end to end on one machine, without the gateway: Chrome sends a canvas (and
//! a tone) to core::laptop, and this program reads the picture and the sound as the renderer and
//! the mixer do. One JSON line a second; the canvas carries its send time (research/guest-laptop).
//! Like an operator, it puts the card on air from the 4th to the 8th second after the picture
//! arrives, so the page shows both answers on its "air" channel.
//!
//! cargo run --release --example laptop_loopback -- [port] [seconds]
//! then open http://<this PC's LAN address>:<port>/?auto=1&audio=1&fps=60 in Chrome or Edge.

use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

const CELL: usize = 24;
const BITS: usize = 48;
const ORIGIN: (usize, usize) = (24, 24);

fn main() {
    let mut args = std::env::args().skip(1);
    let port: u16 = args.next().and_then(|a| a.parse().ok()).unwrap_or(8200);
    let seconds: u64 = args.next().and_then(|a| a.parse().ok()).unwrap_or(20);
    let http = TcpListener::bind(("0.0.0.0", port)).expect("bind http");
    std::thread::spawn(move || {
        for stream in http.incoming().flatten() {
            std::thread::spawn(move || serve(stream));
        }
    });
    let laptop = core::laptop::input();
    let mut picture = laptop.video_source();
    let mut sound: Option<audio::Source> = None;
    let start = Instant::now();
    let (mut shown, mut latencies, mut sizes_ok) = (0u32, Vec::new(), true);
    let (mut heard, mut short, mut peak) = (0usize, 0u32, 0f32);
    let mut buf = vec![0f32; 2 * 800];
    let mut tick = Instant::now();
    let mut connected: Option<Instant> = None;
    while start.elapsed() < Duration::from_secs(seconds + 15) {
        std::thread::sleep(Duration::from_micros(16_667)); // a 60 Hz output
        if let Some(f) = picture.frame_at(start.elapsed().as_secs_f64()) {
            shown += 1;
            sizes_ok &= (f.width, f.height) == core::laptop::SIZE;
            if let renderer::video::Pixels::Nv12 { y, .. } = &f.pixels {
                let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis() as u32;
                latencies.push(now.wrapping_sub(read_code(y, f.width as usize)) as i32);
            }
        }
        // The mixer takes about one output frame of sound at a time once the card is live.
        let status = laptop.status();
        if status.state == api::pb::LaptopState::Connected as i32 {
            let since = connected.get_or_insert_with(Instant::now).elapsed().as_secs();
            laptop.set_on_air((4..8).contains(&since));
        }
        if sound.is_none() && status.sound {
            sound = Some(laptop.sound_source());
        }
        if let Some(s) = sound.as_mut() {
            let got = s.read(&mut buf);
            heard += got;
            short += u32::from(got < 800);
            peak = buf[..got * 2].iter().fold(peak, |m, x| m.max(x.abs()));
        }
        if tick.elapsed() >= Duration::from_secs(1) {
            tick = Instant::now();
            latencies.sort_unstable();
            let median = latencies.get(latencies.len() / 2).copied();
            println!(
                "{{\"t\":{},\"at\":{},\"state\":{},\"size\":\"{}x{}\",\"fps_decoded\":{},\"shown\":{shown},\"all_1920x1080\":{sizes_ok},\"latency_ms_median\":{},\"sound\":{},\"sound_frames\":{heard},\"short_reads\":{short},\"peak\":{peak:.2},\"on_air\":{}}}",
                start.elapsed().as_secs(), SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis(), status.state, status.width, status.height, status.fps,
                median.map_or("null".into(), |m| m.to_string()), status.sound,
                connected.is_some_and(|t| (4..8).contains(&t.elapsed().as_secs())),
            );
            (shown, heard, short, peak) = (0, 0, 0, 0.0);
            latencies.clear();
        }
    }
}

fn read_code(y: &[u8], stride: usize) -> u32 {
    let mut bits = 0u64;
    for i in 0..BITS {
        let (cx, cy) = (ORIGIN.0 + i * CELL + CELL / 2, ORIGIN.1 + CELL / 2);
        let mut sum = 0u32;
        for dy in 0..6 {
            for dx in 0..6 {
                sum += u32::from(y.get((cy - 3 + dy) * stride + cx - 3 + dx).copied().unwrap_or(0));
            }
        }
        bits = (bits << 1) | u64::from(sum / 36 > 128);
    }
    (bits >> 16) as u32
}

#[derive(serde::Deserialize)]
struct Offer {
    sdp: String,
    #[serde(default)]
    laptop: String,
    #[serde(default)]
    turn: Option<core::laptop::Turn>,
}

fn serve(mut stream: TcpStream) -> std::io::Result<()> {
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
        if let Some((k, v)) = h.split_once(':') && k.eq_ignore_ascii_case("content-length") {
            length = v.trim().parse().unwrap_or(0);
        }
    }
    let mut body = vec![0; length.min(1 << 20)];
    reader.read_exact(&mut body)?;
    let body = String::from_utf8_lossy(&body).into_owned();
    let (status, kind, reply) = match (method.as_str(), path.split('?').next().unwrap_or("/")) {
        ("GET", "/") => ("200 OK", "text/html; charset=utf-8", include_str!("../../research/guest-laptop/sender.html").to_owned()),
        // The research page posts its SDP; the e2e booth posts the gateway's laptop_offer event.
        ("POST", "/whip") => {
            let offer = serde_json::from_str(&body).unwrap_or(Offer { sdp: body, laptop: String::new(), turn: None });
            match core::laptop::input().offer(&offer.sdp, &offer.laptop, offer.turn.as_ref()) {
                Ok(sdp) => ("201 Created", "application/sdp", sdp),
                Err(e) => ("409 Conflict", "text/plain", e.to_owned()),
            }
        }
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
