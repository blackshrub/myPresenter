//! Loopback transports between a core process and a client process, on Linux and Windows.
//!   transport run <kind> rtt <n> [--client <exe>]               round trip of a go-to-slide command and its ack
//!   transport run <kind> stream <rate> <secs> [--client <exe>]  core pushes slide events; CPU of both sides
//!   transport serve <kind>                                      the core side (started by `run`)
//!   transport client <kind> rtt <n> | stream <rate> <secs>      the Rust client (started by `run` unless --client)
//! kinds: ws-json, ws-msgpack, tcp-json, uds-json (AF_UNIX), pipe-json (Windows named pipe), grpc, grpc-bidi
//! `run` starts server and client as child processes and samples both processes' CPU time between the
//! client's "cpu-start" and "cpu-end" lines, so the Dart client is measured the same way as the Rust one.
//! It prints one markdown row. Each side runs a current-thread tokio runtime.

use api_bench::*;
use futures_util::{SinkExt, StreamExt};
use socket2::{Domain, SockAddr, Socket, Type};
use std::io::BufRead;
use std::pin::Pin;
use std::time::{Duration, Instant};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio_tungstenite::WebSocketStream;
use tokio_tungstenite::tungstenite::Message;

// Below the ephemeral range: a retrying connect to a port in it can connect to itself.
const TCP: &str = "127.0.0.1:17811";
#[cfg(windows)]
const PIPE: &str = r"\\.\pipe\mypresenter-bench";

/// AF_UNIX socket path; `run` passes it to both children (the Dart client reads it too).
fn uds_path() -> std::path::PathBuf {
    std::env::var_os("MP_BENCH_UDS").map_or_else(|| std::env::temp_dir().join("mypresenter-bench.sock"), Into::into)
}

#[derive(Clone, Copy, PartialEq)]
enum Enc {
    Json,
    Msgpack,
}
fn enc<T: serde::Serialize>(e: Enc, v: &T) -> Vec<u8> {
    match e {
        Enc::Json => serde_json::to_vec(v).unwrap(),
        Enc::Msgpack => rmp_serde::to_vec_named(v).unwrap(),
    }
}
fn dec<T: serde::de::DeserializeOwned>(e: Enc, b: &[u8]) -> T {
    match e {
        Enc::Json => serde_json::from_slice(b).unwrap(),
        Enc::Msgpack => rmp_serde::from_slice(b).unwrap(),
    }
}

trait Duplex: AsyncRead + AsyncWrite + Unpin + Send {}
impl<T: AsyncRead + AsyncWrite + Unpin + Send> Duplex for T {}

/// A framed connection: WebSocket messages, or u32-length-prefixed frames on a byte stream
/// (TCP, AF_UNIX, named pipe).
enum Conn {
    Ws(WebSocketStream<TcpStream>, Enc),
    Framed(Box<dyn Duplex>),
}

impl Conn {
    async fn send(&mut self, b: Vec<u8>) {
        match self {
            Conn::Ws(ws, Enc::Json) => ws.send(Message::Text(String::from_utf8(b).unwrap().into())).await.unwrap(),
            Conn::Ws(ws, Enc::Msgpack) => ws.send(Message::Binary(b.into())).await.unwrap(),
            Conn::Framed(s) => {
                let mut f = Vec::with_capacity(b.len() + 4);
                f.extend_from_slice(&(b.len() as u32).to_le_bytes());
                f.extend_from_slice(&b);
                s.write_all(&f).await.unwrap();
            }
        }
    }
    async fn recv(&mut self) -> Option<Vec<u8>> {
        match self {
            Conn::Ws(ws, _) => loop {
                match ws.next().await?.ok()? {
                    Message::Text(t) => return Some(t.as_bytes().to_vec()),
                    Message::Binary(b) => return Some(b.to_vec()),
                    Message::Close(_) => return None,
                    _ => {}
                }
            },
            Conn::Framed(s) => {
                let n = s.read_u32_le().await.ok()? as usize;
                let mut b = vec![0; n];
                s.read_exact(&mut b).await.ok()?;
                Some(b)
            }
        }
    }
}

fn parse(kind: &str) -> (&str, Enc) {
    let (t, e) = kind.split_once('-').unwrap_or((kind, "json"));
    (t, if e == "msgpack" { Enc::Msgpack } else { Enc::Json })
}

/// AF_UNIX through socket2 (Linux and Windows 10 1803+), driven by tokio as a stream socket.
/// tokio has no AF_UNIX type on Windows; its TcpStream only needs a pollable stream socket.
fn uds_into_tokio(s: Socket) -> TcpStream {
    s.set_nonblocking(true).unwrap();
    TcpStream::from_std(std::net::TcpStream::from(s)).unwrap()
}

// ---------------- server ----------------

async fn serve_conn(mut c: Conn, e: Enc) {
    let mut seq = 0u64;
    while let Some(msg) = c.recv().await {
        if let Some(rest) = msg.strip_prefix(b"sub ") {
            let s = std::str::from_utf8(rest).unwrap();
            let (rate, secs) = s.split_once(' ').unwrap();
            let (rate, secs): (u64, u64) = (rate.parse().unwrap(), secs.parse().unwrap());
            let mut tick = tokio::time::interval(Duration::from_secs_f64(1.0 / rate as f64));
            for _ in 0..rate * secs {
                tick.tick().await;
                seq += 1;
                let mut ev = slide_changed(seq);
                if let EventKind::SlideChanged { at, .. } = &mut ev.kind {
                    *at = mono();
                }
                c.send(enc(e, &ev)).await;
            }
            continue;
        }
        let cmd: Command = dec(e, &msg);
        seq += 1;
        c.send(enc(e, &Ack { id: cmd.id, seq })).await;
    }
}

struct Svc;
type Bs<T> = Pin<Box<dyn futures_util::Stream<Item = Result<T, tonic::Status>> + Send>>;

#[tonic::async_trait]
impl pb::show_server::Show for Svc {
    async fn go(&self, r: tonic::Request<pb::Command>) -> Result<tonic::Response<pb::Ack>, tonic::Status> {
        let c = r.into_inner();
        Ok(tonic::Response::new(pb::Ack { id: c.id, seq: c.id + 1 }))
    }
    type PingStream = Bs<pb::Ack>;
    async fn ping(&self, r: tonic::Request<tonic::Streaming<pb::Command>>) -> Result<tonic::Response<Self::PingStream>, tonic::Status> {
        let mut inbound = r.into_inner();
        let out = async_stream(move |tx| async move {
            while let Some(Ok(c)) = inbound.next().await {
                if tx.send(Ok(pb::Ack { id: c.id, seq: c.id + 1 })).await.is_err() {
                    break;
                }
            }
        });
        Ok(tonic::Response::new(out))
    }
    type EventsStream = Bs<pb::Event>;
    async fn events(&self, r: tonic::Request<pb::Subscribe>) -> Result<tonic::Response<Self::EventsStream>, tonic::Status> {
        let s = r.into_inner();
        let out = async_stream(move |tx| async move {
            let mut tick = tokio::time::interval(Duration::from_secs_f64(1.0 / s.rate as f64));
            for seq in 1..=(s.rate as u64 * s.seconds as u64) {
                tick.tick().await;
                let mut ev = slide_changed(seq);
                if let EventKind::SlideChanged { at, .. } = &mut ev.kind {
                    *at = mono();
                }
                if tx.send(Ok(to_pb_event(&ev))).await.is_err() {
                    break;
                }
            }
        });
        Ok(tonic::Response::new(out))
    }
}

/// A boxed stream fed by a task, through a small channel.
fn async_stream<T: Send + 'static, F: std::future::Future<Output = ()> + Send + 'static>(
    f: impl FnOnce(tokio::sync::mpsc::Sender<Result<T, tonic::Status>>) -> F,
) -> Bs<T> {
    let (tx, rx) = tokio::sync::mpsc::channel(64);
    tokio::spawn(f(tx));
    Box::pin(tokio_stream::wrappers::ReceiverStream::new(rx))
}

async fn serve(kind: &str) {
    // Windows wakes timers on a 15.6 ms tick unless asked; the 1 ms event pacing needs 1 ms.
    #[cfg(windows)]
    unsafe {
        windows_sys::Win32::Media::timeBeginPeriod(1);
    }
    let (t, e) = parse(kind);
    match t {
        "grpc" => {
            tonic::transport::Server::builder()
                .add_service(pb::show_server::ShowServer::new(Svc))
                .serve(TCP.parse().unwrap())
                .await
                .unwrap();
        }
        "uds" => {
            let path = uds_path();
            let _ = std::fs::remove_file(&path);
            let l = Socket::new(Domain::UNIX, Type::STREAM, None).unwrap();
            l.bind(&SockAddr::unix(&path).unwrap()).unwrap();
            l.listen(16).unwrap();
            // socket2 accepts AF_UNIX peers; tokio's TcpListener would fail to parse their address.
            let rt = tokio::runtime::Handle::current();
            std::thread::spawn(move || {
                loop {
                    let (s, _) = l.accept().unwrap();
                    rt.spawn(async move { serve_conn(Conn::Framed(Box::new(uds_into_tokio(s))), e).await });
                }
            });
            std::future::pending::<()>().await
        }
        "pipe" => serve_pipe(e).await,
        _ => {
            let l = TcpListener::bind(TCP).await.unwrap();
            loop {
                let (s, _) = l.accept().await.unwrap();
                s.set_nodelay(true).unwrap();
                let ws = t == "ws";
                tokio::spawn(async move {
                    // A failed handshake (a stray non-WebSocket connection) drops that connection only.
                    let c = if ws {
                        match tokio_tungstenite::accept_async(s).await {
                            Ok(w) => Conn::Ws(w, e),
                            Err(_) => return,
                        }
                    } else {
                        Conn::Framed(Box::new(s))
                    };
                    serve_conn(c, e).await
                });
            }
        }
    }
}

#[cfg(windows)]
async fn serve_pipe(e: Enc) {
    use tokio::net::windows::named_pipe::ServerOptions;
    let mut server = ServerOptions::new().first_pipe_instance(true).create(PIPE).unwrap();
    loop {
        server.connect().await.unwrap();
        // The next instance must exist before the connected one is handed off, or clients see "busy".
        let c = std::mem::replace(&mut server, ServerOptions::new().create(PIPE).unwrap());
        tokio::spawn(serve_conn(Conn::Framed(Box::new(c)), e));
    }
}
#[cfg(not(windows))]
async fn serve_pipe(_: Enc) {
    panic!("named pipes are Windows-only");
}

// ---------------- Rust client ----------------

#[cfg(windows)]
fn pipe_open() -> std::io::Result<Conn> {
    tokio::net::windows::named_pipe::ClientOptions::new().open(PIPE).map(|c| Conn::Framed(Box::new(c)))
}
#[cfg(not(windows))]
fn pipe_open() -> std::io::Result<Conn> {
    Err(std::io::Error::other("named pipes are Windows-only"))
}

async fn try_connect(t: &str, e: Enc) -> std::io::Result<Conn> {
    match t {
        "uds" => {
            let s = Socket::new(Domain::UNIX, Type::STREAM, None)?;
            s.connect(&SockAddr::unix(uds_path())?)?;
            Ok(Conn::Framed(Box::new(uds_into_tokio(s))))
        }
        "pipe" => pipe_open(),
        _ => {
            let s = TcpStream::connect(TCP).await?;
            s.set_nodelay(true)?;
            if t == "ws" {
                let (ws, _) = tokio_tungstenite::client_async("ws://127.0.0.1/", s).await.map_err(std::io::Error::other)?;
                Ok(Conn::Ws(ws, e))
            } else {
                Ok(Conn::Framed(Box::new(s)))
            }
        }
    }
}

/// Retries while the freshly started server comes up.
async fn connect(kind: &str) -> Conn {
    let (t, e) = parse(kind);
    let mut last = None;
    for _ in 0..250 {
        match try_connect(t, e).await {
            Ok(c) => return c,
            Err(x) => last = Some(x),
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    panic!("could not connect to the {kind} server: {last:?}");
}

async fn grpc_client() -> pb::show_client::ShowClient<tonic::transport::Channel> {
    for _ in 0..250 {
        if let Ok(c) = pb::show_client::ShowClient::connect(format!("http://{TCP}")).await {
            return c;
        }
        tokio::time::sleep(Duration::from_millis(20)).await;
    }
    panic!("grpc server did not start");
}

fn pb_cmd(i: u64) -> pb::Command {
    pb::Command { id: i, go: Some(pb::GoToSlide { presentation_id: MEDIAN_SONG.into(), index: 4 }) }
}

async fn rtt(kind: &str, n: u64) -> Vec<u64> {
    let warm = 2000;
    let mut out = Vec::with_capacity(n as usize);
    let mut keep = |i: u64, t: Instant| {
        if i >= warm {
            out.push(t.elapsed().as_nanos() as u64);
        }
    };
    match kind {
        "grpc" => {
            let mut c = grpc_client().await;
            for i in 0..n + warm {
                let t = Instant::now();
                let a = c.go(pb_cmd(i)).await.unwrap().into_inner();
                assert_eq!(a.id, i);
                keep(i, t);
            }
        }
        "grpc-bidi" => {
            let mut c = grpc_client().await;
            let (tx, rx) = tokio::sync::mpsc::channel(4);
            let mut acks = c.ping(tokio_stream::wrappers::ReceiverStream::new(rx)).await.unwrap().into_inner();
            for i in 0..n + warm {
                let t = Instant::now();
                tx.send(pb_cmd(i)).await.unwrap();
                let a = acks.next().await.unwrap().unwrap();
                assert_eq!(a.id, i);
                keep(i, t);
            }
        }
        _ => {
            let e = parse(kind).1;
            let mut c = connect(kind).await;
            for i in 0..n + warm {
                let t = Instant::now();
                c.send(enc(e, &go_command(i))).await;
                let a: Ack = dec(e, &c.recv().await.unwrap());
                assert_eq!(a.id, i);
                keep(i, t);
            }
        }
    }
    out
}

/// Receives `rate * secs` events between "cpu-start" and "cpu-end"; returns one-way latencies in ns.
async fn stream(kind: &str, rate: u64, secs: u64) -> Vec<u64> {
    let total = rate * secs;
    let mut lat = Vec::with_capacity(total as usize);
    let latency = |ev_at: f64| ((mono() - ev_at).max(0.0) * 1e9) as u64;
    if kind == "grpc" {
        let mut c = grpc_client().await;
        println!("cpu-start");
        let mut st = c.events(pb::Subscribe { rate: rate as u32, seconds: secs as u32 }).await.unwrap().into_inner();
        while let Some(Ok(ev)) = st.next().await {
            if let Some(pb::event::Kind::SlideChanged(s)) = ev.kind {
                lat.push(latency(s.at));
            }
        }
    } else {
        let e = parse(kind).1;
        let mut c = connect(kind).await;
        println!("cpu-start");
        c.send(format!("sub {rate} {secs}").into_bytes()).await;
        for _ in 0..total {
            let ev: Event = dec(e, &c.recv().await.unwrap());
            if let EventKind::SlideChanged { at, .. } = ev.kind {
                lat.push(latency(at));
            }
        }
    }
    println!("cpu-end");
    assert_eq!(lat.len() as u64, total);
    lat
}

/// Microseconds at quantile `q` of sorted nanoseconds.
fn q_us(ns: &[u64], q: f64) -> f64 {
    ns[((ns.len() as f64 - 1.0) * q) as usize] as f64 / 1000.0
}

/// Client output protocol, shared with the Dart client:
///   result rtt <p50 us> <p99 us> <p99.9 us> <max us> <n>
///   result stream <events> <one-way p50 us or -> <one-way p99 us or ->
async fn client(kind: &str, mode: &str, a: &[String]) {
    match mode {
        "rtt" => {
            let n = a.first().map_or(20000, |s| s.parse().unwrap());
            let mut ns = rtt(kind, n).await;
            ns.sort_unstable();
            println!("result rtt {:.1} {:.1} {:.1} {:.1} {}", q_us(&ns, 0.5), q_us(&ns, 0.99), q_us(&ns, 0.999), q_us(&ns, 1.0), ns.len());
        }
        "stream" => {
            let mut ns = stream(kind, a[0].parse().unwrap(), a[1].parse().unwrap()).await;
            ns.sort_unstable();
            println!("result stream {} {:.1} {:.1}", ns.len(), q_us(&ns, 0.5), q_us(&ns, 0.99));
        }
        _ => panic!("mode {mode}"),
    }
}

// ---------------- driver ----------------

/// Starts server and client, samples their CPU, prints one markdown row. Returns the exit code.
fn run(args: &[String]) -> i32 {
    let split = args.iter().position(|a| a == "--client").unwrap_or(args.len());
    let (bench, ext) = (&args[..split], args.get(split + 1));
    let kind = bench[0].as_str();
    let test = match bench[1].as_str() {
        "stream" => format!("stream {}/s {}s", bench[2], bench[3]),
        _ => bench[1..].join(" "),
    };
    let me = std::env::current_exe().unwrap();
    let uds = uds_path();
    let serve_kind = if kind == "grpc-bidi" { "grpc" } else { kind };
    let mut server = std::process::Command::new(&me).args(["serve", serve_kind]).env("MP_BENCH_UDS", &uds).spawn().unwrap();
    let (label, mut cmd) = match ext {
        Some(exe) => {
            let label = std::path::Path::new(exe).file_stem().unwrap().to_string_lossy().into_owned();
            (label, std::process::Command::new(exe))
        }
        None => {
            let mut c = std::process::Command::new(&me);
            c.arg("client");
            ("rust".to_string(), c)
        }
    };
    let mut child = cmd.args(bench).env("MP_BENCH_UDS", &uds).stdout(std::process::Stdio::piped()).spawn().unwrap();
    let (mut start, mut cpu, mut result) = (None, None, None);
    for line in std::io::BufReader::new(child.stdout.take().unwrap()).lines() {
        let line = line.unwrap();
        match line.trim() {
            "cpu-start" => start = Some((Instant::now(), cpu_seconds(server.id()), cpu_seconds(child.id()))),
            "cpu-end" => {
                let (t0, s0, c0) = start.expect("cpu-end before cpu-start");
                let wall = t0.elapsed().as_secs_f64();
                cpu = Some(((cpu_seconds(server.id()) - s0) / wall * 100.0, (cpu_seconds(child.id()) - c0) / wall * 100.0));
            }
            l if l.starts_with("result ") => result = Some(l.to_string()),
            l => eprintln!("  {label}: {l}"),
        }
    }
    let status = child.wait().unwrap();
    server.kill().ok();
    server.wait().ok();
    let f: Vec<&str> = result.as_deref().unwrap_or("").split_whitespace().collect();
    let (cpu_s, cpu_c) = cpu.map_or(("-".into(), "-".into()), |(s, c)| (format!("{s:.1}%"), format!("{c:.1}%")));
    match f.get(1) {
        Some(&"rtt") => println!("| {kind} | {label} | {test} | {} us | {} us | {} us | - | - | - |", f[2], f[3], f[4]),
        Some(&"stream") => {
            let ow = if f[3] == "-" { "-".to_string() } else { format!("{} / {} us", f[3], f[4]) };
            println!("| {kind} | {label} | {test} | - | - | - | {cpu_s} | {cpu_c} | {ow} |")
        }
        _ => {
            println!("| {kind} | {label} | {test} | FAILED ({status}) | | | | | |");
            return 1;
        }
    }
    0
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let rt = tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
    match args.get(1).map(String::as_str) {
        Some("serve") => rt.block_on(serve(&args[2])),
        Some("client") => rt.block_on(client(&args[2], &args[3], &args[4..])),
        Some("run") => std::process::exit(run(&args[2..])),
        _ => {
            eprintln!("usage: transport run <kind> rtt <n> | stream <rate> <secs> [--client <exe>]  (see the file header)");
            std::process::exit(2);
        }
    }
}
