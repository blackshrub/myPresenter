//! WebSocket server libraries for the API: tokio-tungstenite, axum (tungstenite inside) and
//! fastwebsockets (behind axum routing), with the same tokio-tungstenite client. Each server runs
//! as a child process on a current-thread runtime. Measures: round trip of a 100-byte binary
//! message, server CPU per 100,000 telemetry-sized (315-byte) messages sent flat out, and server CPU
//! at 1,000 messages/s. Linux only (CPU from /proc). Run: cargo run --release --example ws_servers

use futures_util::{SinkExt, StreamExt};
use std::time::{Duration, Instant};
use tokio::net::{TcpListener, TcpStream};
use tokio_tungstenite::tungstenite::Message;

const ADDR: &str = "127.0.0.1:17901"; // below the ephemeral range: no self-connects while retrying

/// What the server does with one client message: echo it, or answer "flood N" / "rate N SECS"
/// with that many 315-byte messages, then "done".
enum Ask {
    Echo,
    Flood(u64),
    Rate(u64, u64),
}
fn ask(b: &[u8]) -> Ask {
    let s = std::str::from_utf8(b).unwrap_or("");
    let f: Vec<&str> = s.split(' ').collect();
    match f[0] {
        "flood" => Ask::Flood(f[1].parse().unwrap()),
        "rate" => Ask::Rate(f[1].parse().unwrap(), f[2].parse().unwrap()),
        _ => Ask::Echo,
    }
}
const PAYLOAD: [u8; 315] = [7; 315];

fn ticker(rate: u64) -> tokio::time::Interval {
    tokio::time::interval(Duration::from_secs_f64(1.0 / rate as f64))
}

async fn serve_tungstenite() {
    let l = TcpListener::bind(ADDR).await.unwrap();
    loop {
        let (s, _) = l.accept().await.unwrap();
        s.set_nodelay(true).unwrap();
        tokio::spawn(async move {
            let Ok(mut ws) = tokio_tungstenite::accept_async(s).await else { return };
            while let Some(Ok(m)) = ws.next().await {
                let data = match &m {
                    Message::Binary(b) => b.to_vec(),
                    Message::Text(t) => t.as_bytes().to_vec(),
                    _ => continue,
                };
                match ask(&data) {
                    Ask::Echo => ws.send(Message::Binary(data.into())).await.unwrap(),
                    Ask::Flood(n) => {
                        for _ in 0..n {
                            ws.feed(Message::Binary(PAYLOAD.to_vec().into())).await.unwrap();
                        }
                        ws.send(Message::Text("done".into())).await.unwrap();
                    }
                    Ask::Rate(r, secs) => {
                        let mut tick = ticker(r);
                        for _ in 0..r * secs {
                            tick.tick().await;
                            ws.send(Message::Binary(PAYLOAD.to_vec().into())).await.unwrap();
                        }
                        ws.send(Message::Text("done".into())).await.unwrap();
                    }
                }
            }
        });
    }
}

async fn serve_axum() {
    use axum::extract::ws::{Message as M, WebSocket, WebSocketUpgrade};
    async fn handle(mut ws: WebSocket) {
        while let Some(Ok(m)) = ws.recv().await {
            let data = match &m {
                M::Binary(b) => b.to_vec(),
                M::Text(t) => t.as_bytes().to_vec(),
                _ => continue,
            };
            match ask(&data) {
                Ask::Echo => ws.send(M::Binary(data.into())).await.unwrap(),
                Ask::Flood(n) => {
                    for _ in 0..n {
                        ws.feed(M::Binary(PAYLOAD.to_vec().into())).await.unwrap();
                    }
                    ws.send(M::Text("done".into())).await.unwrap();
                }
                Ask::Rate(r, secs) => {
                    let mut tick = ticker(r);
                    for _ in 0..r * secs {
                        tick.tick().await;
                        ws.send(M::Binary(PAYLOAD.to_vec().into())).await.unwrap();
                    }
                    ws.send(M::Text("done".into())).await.unwrap();
                }
            }
        }
    }
    let app = axum::Router::new().route("/", axum::routing::get(|ws: WebSocketUpgrade| async { ws.on_upgrade(handle) }));
    use axum::serve::ListenerExt;
    let l = TcpListener::bind(ADDR).await.unwrap().tap_io(|s| {
        let _ = s.set_nodelay(true);
    });
    axum::serve(l, app.into_make_service()).await.unwrap();
}

async fn serve_fastwebsockets() {
    use fastwebsockets::{FragmentCollector, Frame, OpCode, Payload, upgrade::IncomingUpgrade};
    async fn handle(ws: IncomingUpgrade) -> impl axum::response::IntoResponse {
        let (response, fut) = ws.upgrade().unwrap();
        tokio::spawn(async move {
            let mut ws = FragmentCollector::new(fut.await.unwrap());
            loop {
                let Ok(frame) = ws.read_frame().await else { return };
                let data = match frame.opcode {
                    OpCode::Binary | OpCode::Text => frame.payload.to_vec(),
                    OpCode::Close => return,
                    _ => continue,
                };
                match ask(&data) {
                    Ask::Echo => ws.write_frame(Frame::binary(Payload::Owned(data))).await.unwrap(),
                    Ask::Flood(n) => {
                        for _ in 0..n {
                            ws.write_frame(Frame::binary(Payload::Borrowed(&PAYLOAD))).await.unwrap();
                        }
                        ws.write_frame(Frame::text(Payload::Borrowed(b"done"))).await.unwrap();
                    }
                    Ask::Rate(r, secs) => {
                        let mut tick = ticker(r);
                        for _ in 0..r * secs {
                            tick.tick().await;
                            ws.write_frame(Frame::binary(Payload::Borrowed(&PAYLOAD))).await.unwrap();
                        }
                        ws.write_frame(Frame::text(Payload::Borrowed(b"done"))).await.unwrap();
                    }
                }
            }
        });
        response
    }
    let app = axum::Router::new().route("/", axum::routing::get(handle));
    use axum::serve::ListenerExt;
    let l = TcpListener::bind(ADDR).await.unwrap().tap_io(|s| {
        let _ = s.set_nodelay(true);
    });
    axum::serve(l, app.into_make_service()).await.unwrap();
}

fn cpu(pid: u32) -> f64 {
    let s = std::fs::read_to_string(format!("/proc/{pid}/stat")).unwrap();
    let f: Vec<&str> = s.rsplit(')').next().unwrap().split_whitespace().collect();
    (f[11].parse::<f64>().unwrap() + f[12].parse::<f64>().unwrap()) / unsafe { libc::sysconf(libc::_SC_CLK_TCK) } as f64
}

async fn client(server: u32) -> String {
    let mut ws = loop {
        if let Ok(s) = TcpStream::connect(ADDR).await {
            s.set_nodelay(true).unwrap();
            if let Ok((ws, _)) = tokio_tungstenite::client_async(format!("ws://{ADDR}/"), s).await {
                break ws;
            }
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    };
    let msg = vec![1u8; 100];
    let mut ns = Vec::new();
    for i in 0..22_000 {
        let t = Instant::now();
        ws.send(Message::Binary(msg.clone().into())).await.unwrap();
        let _ = ws.next().await.unwrap().unwrap();
        if i >= 2000 {
            ns.push(t.elapsed().as_nanos() as u64);
        }
    }
    ns.sort_unstable();
    let q = |p: f64| ns[((ns.len() - 1) as f64 * p) as usize] as f64 / 1000.0;
    let mut run = async |ask: String| {
        let c0 = cpu(server);
        let t = Instant::now();
        ws.send(Message::Text(ask.into())).await.unwrap();
        let mut n = 0u64;
        while let Some(Ok(m)) = ws.next().await {
            if matches!(m, Message::Text(_)) {
                break;
            }
            n += 1;
        }
        (n, cpu(server) - c0, t.elapsed().as_secs_f64())
    };
    let (n, flood_cpu, flood_s) = run("flood 200000".into()).await;
    let (_, rate_cpu, rate_s) = run("rate 1000 5".into()).await;
    format!(
        "{:.1} | {:.1} | {:.0} | {:.0} | {:.1}%",
        q(0.5),
        q(0.99),
        flood_cpu / n as f64 * 1e5 * 1e3,
        n as f64 / flood_s / 1e3,
        rate_cpu / rate_s * 100.0
    )
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let rt = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
    if args.get(1).map(String::as_str) == Some("serve") {
        return rt.block_on(async {
            match args[2].as_str() {
                "tokio-tungstenite" => serve_tungstenite().await,
                "axum" => serve_axum().await,
                _ => serve_fastwebsockets().await,
            }
        });
    }
    println!("| server | RTT p50 us | RTT p99 us | server CPU ms per 100k messages | thousand messages/s flat out | server CPU at 1,000/s |");
    println!("|---|---|---|---|---|---|");
    for lib in ["tokio-tungstenite", "axum", "fastwebsockets"] {
        let mut child = std::process::Command::new(std::env::current_exe().unwrap()).args(["serve", lib]).spawn().unwrap();
        let row = rt.block_on(client(child.id()));
        println!("| {lib} | {row} |");
        child.kill().ok();
        child.wait().ok();
    }
}
