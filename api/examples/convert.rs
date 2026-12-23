//! Cost of keeping engine::model separate from the wire types: model -> protobuf -> bytes for a full
//! library sync and for one presentation, the reverse for edits coming in, and an exact round trip
//! over the real library. Also compares the two JSON forms (pbjson canonical vs serde derive
//! attributes) on telemetry, an edit event, a presentation and the whole library.
//! Run: cargo run --release --example convert (MYPRESENTER_LIBRARY names a library.json)

#[allow(clippy::all, dead_code)]
mod attrs {
    include!("support/pb_serde_attrs.rs");
}

use api::{convert, pb};
use engine::model::Library;
use prost::Message;
use std::time::Instant;

fn us<T>(mut f: impl FnMut() -> T) -> f64 {
    let mut n = 1u64;
    loop {
        let t = Instant::now();
        for _ in 0..n {
            std::hint::black_box(f());
        }
        let e = t.elapsed();
        if e.as_millis() >= 300 {
            return e.as_secs_f64() * 1e6 / n as f64;
        }
        n *= 2;
    }
}
fn fmt(us: f64) -> String {
    if us >= 1000.0 { format!("{:.1} ms", us / 1000.0) } else { format!("{us:.2} us") }
}

fn telemetry() -> pb::Telemetry {
    pb::Telemetry {
        frame: 182_331,
        time: 6083.25,
        wall_clock_ms: 1_797_000_000_000,
        presentation_id: "91b153cd-e588-4a9b-9aa0-1f53d5a08822".into(),
        slide: Some(3),
        slides: 9,
        transition_progress: 0.4,
        look: Some("Lirik".into()),
        timers: vec![
            pb::TimerState { name: "P&W".into(), remaining: 1834.4, running: true },
            pb::TimerState { name: "Khotbah".into(), remaining: 2400.0, running: false },
        ],
        stage_message: None,
        props: vec![],
        background: Some("C:\\Media\\Assets\\Shimmering Symbols Balance - Slow - HD 1080.mp4".into()),
        stage_layouts: vec![
            pb::StageLayoutState { screen_id: "d5600763-0652-40aa-ac91-eebd44202896".into(), layout: "Lirik".into(), ..Default::default() },
            pb::StageLayoutState { screen_id: "8705a7fd-082e-4913-9ef7-7b1b41f658c1".into(), layout: "Multiview".into(), ..Default::default() },
        ],
        playlist: Some("2b8a7c0e-1d3f-4e5a-9b6c-7d8e9f0a1b2c".into()),
        playlist_item: Some(4),
        audio: None,
        outputs: vec![],
        audio_state: None,
        arrangement: None,
        ..Default::default()
    }
}

fn edit_event() -> pb::Event {
    pb::Event {
        seq: 48_213,
        kind: Some(pb::event::Kind::PresentationChanged(pb::PresentationChanged {
            id: "91b153cd-e588-4a9b-9aa0-1f53d5a08822".into(),
            revision: 7,
            ops: vec![pb::PresentationOp {
                op: Some(pb::presentation_op::Op::SetSlideText(pb::SlideText {
                    slide_id: "863fcbfa-b0b0-4e68-9548-21dbd5f81134".into(),
                    element: 0,
                    text: "Seluruh hidup ini\nkupersembahkan".into(),
                })),
            }],
            summary: None,
            corrections: vec![],
        })),
    }
}

/// The same message through the derive-based types: protobuf bytes are identical by construction.
fn to_attrs<A: Message + Default>(m: &impl Message) -> A {
    A::decode(&*m.encode_to_vec()).unwrap()
}

fn json_row<P, A>(case: &str, p: &P)
where
    P: Message + serde::Serialize + serde::de::DeserializeOwned,
    A: Message + Default + serde::Serialize + serde::de::DeserializeOwned,
{
    let a: A = to_attrs(p);
    let pj = serde_json::to_vec(p).unwrap();
    let aj = serde_json::to_vec(&a).unwrap();
    println!(
        "| {case} | {} | {} / {} | {} / {} | {} / {} |",
        p.encoded_len(),
        pj.len(),
        aj.len(),
        fmt(us(|| serde_json::to_vec(p).unwrap())),
        fmt(us(|| serde_json::to_vec(&a).unwrap())),
        fmt(us(|| serde_json::from_slice::<P>(&pj).unwrap())),
        fmt(us(|| serde_json::from_slice::<A>(&aj).unwrap())),
    );
}

fn main() {
    let lib: Library = serde_json::from_slice(&std::fs::read(std::env::var("MYPRESENTER_LIBRARY").expect("MYPRESENTER_LIBRARY")).unwrap()).unwrap();
    let song = lib.presentations.iter().find(|p| p.id == "91b153cd-e588-4a9b-9aa0-1f53d5a08822").unwrap();

    // Exact round trip over every presentation and playlist.
    for p in &lib.presentations {
        let back = convert::presentation_back(&convert::presentation(p));
        assert_eq!(serde_json::to_value(&back).unwrap(), serde_json::to_value(p).unwrap(), "round trip of {}", p.id);
    }
    for n in &lib.playlists {
        let back = convert::playlist_back(&convert::playlist(n, &|_| 1)).expect("playlist round trip");
        assert_eq!(serde_json::to_value(&back).unwrap(), serde_json::to_value(n).unwrap());
    }
    println!("round trip model -> protobuf -> model: identical for {} presentations and {} playlist trees\n", lib.presentations.len(), lib.playlists.len());

    let all: Vec<pb::Presentation> = lib.presentations.iter().map(convert::presentation).collect();
    let bytes = all.iter().map(|p| p.encoded_len()).sum::<usize>();
    println!("| case | model -> protobuf types | + encode | protobuf types -> model |");
    println!("|---|---|---|---|");
    println!(
        "| whole library ({} presentations, {:.1} MB binary) | {} | {} | {} |",
        all.len(),
        bytes as f64 / 1e6,
        fmt(us(|| lib.presentations.iter().map(convert::presentation).collect::<Vec<_>>())),
        fmt(us(|| all.iter().map(|p| p.encode_to_vec()).collect::<Vec<_>>())),
        fmt(us(|| all.iter().map(convert::presentation_back).collect::<Vec<_>>())),
    );
    let one = convert::presentation(song);
    println!(
        "| median song ({} bytes binary) | {} | {} | {} |",
        one.encoded_len(),
        fmt(us(|| convert::presentation(song))),
        fmt(us(|| one.encode_to_vec())),
        fmt(us(|| convert::presentation_back(&one))),
    );
    let summaries: Vec<_> = lib.presentations.iter().map(|p| convert::summary(p, 1)).collect();
    let list = pb::PresentationList { items: summaries, seq: 1 };
    println!(
        "| library index (summaries, {} bytes binary) | {} | {} | - |",
        list.encoded_len(),
        fmt(us(|| lib.presentations.iter().map(|p| convert::summary(p, 1)).collect::<Vec<_>>())),
        fmt(us(|| list.encode_to_vec())),
    );

    println!("\n| message | protobuf bytes | JSON bytes pbjson / serde attrs | JSON encode pbjson / attrs | JSON decode pbjson / attrs |");
    println!("|---|---|---|---|---|");
    json_row::<pb::Telemetry, attrs::Telemetry>("telemetry", &telemetry());
    json_row::<pb::Event, attrs::Event>("edit event (one slide text)", &edit_event());
    json_row::<pb::Presentation, attrs::Presentation>("median song", &one);
    let all_msg = pb::PlaylistList { items: vec![], seq: 0 };
    let _ = all_msg;
    let lib_doc = pb::Snapshot { seq: 1, presentations: list.items.clone(), ..Default::default() };
    json_row::<pb::Snapshot, attrs::Snapshot>("snapshot (library index)", &lib_doc);
    let t = telemetry();
    println!("\nsample canonical JSON (pbjson): {}", serde_json::to_string(&t).unwrap());
    println!("sample derive JSON (attrs):    {}", serde_json::to_string(&to_attrs::<attrs::Telemetry>(&t)).unwrap());
}
