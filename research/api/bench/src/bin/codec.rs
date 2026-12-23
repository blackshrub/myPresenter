//! Encode/decode time and size per wire format for: all 1,340 presentations, the median song,
//! a slide-changed event and a 10 Hz timer tick. Also writes the encoded files for the Dart bench.
//! Run: cargo run --release --bin codec

use api_bench::*;
use engine::model::Presentation;
use prost::Message;
use std::io::Write;
use std::time::Instant;

const OUT: &str = "/scratch/work/api-research-data";

/// ns per call, from a loop long enough for the clock to be exact.
fn ns_per<T>(mut f: impl FnMut() -> T) -> f64 {
    let mut n = 1u64;
    loop {
        let t = Instant::now();
        for _ in 0..n {
            std::hint::black_box(f());
        }
        let e = t.elapsed();
        if e.as_millis() >= 300 {
            return e.as_nanos() as f64 / n as f64;
        }
        n *= 2;
    }
}

fn gz(b: &[u8]) -> usize {
    let mut e = flate2::write::DeflateEncoder::new(Vec::new(), flate2::Compression::new(6));
    e.write_all(b).unwrap();
    e.finish().unwrap().len()
}

fn human_ns(ns: f64) -> String {
    if ns >= 1e6 { format!("{:.2} ms", ns / 1e6) } else if ns >= 1e3 { format!("{:.2} us", ns / 1e3) } else { format!("{:.0} ns", ns) }
}

struct Codec<T> {
    name: &'static str,
    enc: Box<dyn Fn(&T) -> Vec<u8>>,
    dec: Box<dyn Fn(&[u8]) -> T>,
}

fn serde_codecs<T: serde::Serialize + serde::de::DeserializeOwned + 'static>() -> Vec<Codec<T>> {
    vec![
        Codec { name: "json serde_json", enc: Box::new(|v| serde_json::to_vec(v).unwrap()), dec: Box::new(|b| serde_json::from_slice(b).unwrap()) },
        Codec { name: "json sonic-rs", enc: Box::new(|v| sonic_rs::to_vec(v).unwrap()), dec: Box::new(|b| sonic_rs::from_slice(b).unwrap()) },
        Codec { name: "msgpack named", enc: Box::new(|v| rmp_serde::to_vec_named(v).unwrap()), dec: Box::new(|b| rmp_serde::from_slice(b).unwrap()) },
        Codec { name: "msgpack positional", enc: Box::new(|v| rmp_serde::to_vec(v).unwrap()), dec: Box::new(|b| rmp_serde::from_slice(b).unwrap()) },
        Codec {
            name: "cbor ciborium",
            enc: Box::new(|v| {
                let mut o = Vec::new();
                ciborium::into_writer(v, &mut o).unwrap();
                o
            }),
            dec: Box::new(|b| ciborium::from_reader(b).unwrap()),
        },
        Codec { name: "flexbuffers", enc: Box::new(|v| flexbuffers::to_vec(v).unwrap()), dec: Box::new(|b| flexbuffers::from_slice(b).unwrap()) },
    ]
}

fn row(case: &str, name: &str, bytes: &[u8], enc_ns: f64, dec_ns: f64) {
    println!(
        "| {case} | {name} | {} | {} | {} | {} |",
        bytes.len(),
        gz(bytes),
        human_ns(enc_ns),
        human_ns(dec_ns)
    );
}

fn bench_serde<T: serde::Serialize + serde::de::DeserializeOwned + PartialEq + 'static>(case: &str, file: &str, v: &T) {
    for c in serde_codecs::<T>() {
        let bytes = (c.enc)(v);
        assert!((c.dec)(&bytes) == *v, "{} round trip of {case}", c.name);
        let enc = ns_per(|| (c.enc)(v));
        let dec = ns_per(|| (c.dec)(&bytes));
        row(case, c.name, &bytes, enc, dec);
        let ext = c.name.replace(' ', "_");
        std::fs::write(format!("{OUT}/{file}.{ext}"), &bytes).unwrap();
    }
}

fn bench_pb<M: Message + Default + PartialEq>(case: &str, file: &str, v: &M) {
    let bytes = v.encode_to_vec();
    assert!(M::decode(&*bytes).unwrap() == *v);
    let enc = ns_per(|| v.encode_to_vec());
    let dec = ns_per(|| M::decode(&*bytes).unwrap());
    row(case, "protobuf prost", &bytes, enc, dec);
    std::fs::write(format!("{OUT}/{file}.protobuf"), &bytes).unwrap();
}

/// Presentations compared by their JSON (the model has no PartialEq).
#[derive(serde::Serialize, serde::Deserialize)]
#[serde(transparent)]
struct Pres(Vec<Presentation>);
impl PartialEq for Pres {
    fn eq(&self, o: &Self) -> bool {
        serde_json::to_vec(&self.0).unwrap() == serde_json::to_vec(&o.0).unwrap()
    }
}
#[derive(serde::Serialize, serde::Deserialize)]
#[serde(transparent)]
struct One(Presentation);
impl PartialEq for One {
    fn eq(&self, o: &Self) -> bool {
        serde_json::to_vec(&self.0).unwrap() == serde_json::to_vec(&o.0).unwrap()
    }
}

fn main() {
    std::fs::create_dir_all(OUT).unwrap();
    let all = load_presentations();
    let song = all.iter().find(|p| p.id == MEDIAN_SONG).unwrap().clone();
    println!("| case | format | bytes | deflate-6 bytes | encode | decode (typed) |");
    println!("|---|---|---|---|---|---|");

    let lib = Pres(all.clone());
    bench_serde("library (1,340 presentations)", "library", &lib);
    let t = Instant::now();
    let pb_lib = pb::Presentations { items: all.iter().map(to_pb).collect() };
    let conv = t.elapsed();
    bench_pb("library (1,340 presentations)", "library", &pb_lib);

    let one = One(song.clone());
    bench_serde("median song (9 slides)", "song", &one);
    bench_pb("median song (9 slides)", "song", &to_pb(&song));

    for (case, file, e) in [("slide changed event", "slide_changed", slide_changed(48211)), ("timer tick (2 timers)", "timer_tick", timer_tick(48212))] {
        bench_serde(case, file, &e);
        bench_pb(case, file, &to_pb_event(&e));
    }
    let cmd = go_command(17);
    bench_serde("go-to-slide command", "command", &cmd);
    let rpc = serde_json::json!({"jsonrpc": "2.0", "id": 17, "method": "show.go", "params": {"presentation_id": MEDIAN_SONG, "index": 4}});
    println!("\nJSON-RPC 2.0 framing of the same command: {} bytes vs {} plain", serde_json::to_vec(&rpc).unwrap().len(), serde_json::to_vec(&cmd).unwrap().len());
    println!("model -> protobuf struct conversion of the whole library: {:.1} ms", conv.as_secs_f64() * 1e3);
    let zj = zstd::encode_all(&serde_json::to_vec(&lib).unwrap()[..], 3).unwrap().len();
    println!("library JSON with zstd-3: {zj} bytes");
}
