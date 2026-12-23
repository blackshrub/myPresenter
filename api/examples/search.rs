//! Library search on the real library: the first search (folds every presentation), later searches
//! (folded text kept per revision), the same search without the kept text, and one edit.
//! Run: cargo run --release --example search [library.json]
//! (default library.json in this folder)

use api::pb;
use api::search::{Index, fold};
use engine::model::{Element, Library};
use std::time::Instant;

fn main() {
    let path = std::env::args()
        .nth(1)
        .unwrap_or("library.json".into());
    let model: Library =
        serde_json::from_slice(&std::fs::read(&path).expect("read library")).expect("parse");
    let text: usize = model
        .presentations
        .iter()
        .flat_map(|p| {
            p.groups
                .iter()
                .flat_map(|g| g.slides.iter().flat_map(|s| s.elements.iter()))
        })
        .map(|e| {
            if let Element::Text(t) = e {
                t.text.len()
            } else {
                0
            }
        })
        .sum();
    println!(
        "{} presentations, {:.1} MB of slide text",
        model.presentations.len(),
        text as f64 / 1e6
    );
    let lib = api::Library::from_model(&model);
    let index = Index::default();
    let q = |s: &str| pb::SearchLibrary {
        query: s.into(),
        ..Default::default()
    };

    let t = Instant::now();
    let r = index.search(&lib, &q("sgala"));
    println!(
        "first search (folds everything): {:.1} ms, {} hits",
        ms(t),
        r.total
    );

    let queries = [
        "sgala",
        "besar setia",
        "kasih",
        "yesus",
        "tuhan",
        "",
        "a",
        "s'gala puji hormat",
        "zzzz",
        // Ctrl+K: di- written apart or joined, a clitic without its hyphen, words out of order
        "disalib",
        "di salib",
        "kasihmu",
        "setia besar",
        "tuhan yesus kasih",
        // the whole word for an elision
        "segala puji",
        "kepada",
        "beri",
    ];
    for s in queries {
        let mut times: Vec<f64> = (0..21)
            .map(|_| {
                let t = Instant::now();
                std::hint::black_box(index.search(&lib, &q(s)));
                ms(t)
            })
            .collect();
        times.sort_by(f64::total_cmp);
        let r = index.search(&lib, &q(s));
        let first = r
            .hits
            .first()
            .map(|h| format!("{} / {}", h.name, h.line))
            .unwrap_or_default();
        println!(
            "{s:>20}: median {:.2} ms, max {:.2} ms, {} hits (by rank {:?}); first: {first}",
            times[10],
            times[20],
            r.total,
            (0..5)
                .map(|k| r.hits.iter().filter(|h| h.rank == k).count())
                .collect::<Vec<_>>()
        );
    }

    // without kept text: fold everything for every search
    let t = Instant::now();
    for _ in 0..5 {
        std::hint::black_box(Index::default().search(&lib, &q("besar setia")));
    }
    println!("folding on every search: {:.1} ms per search", ms(t) / 5.0);

    // one presentation edited: only it is folded again
    let mut lib2 = lib.clone();
    let p = lib2
        .presentations()
        .next()
        .expect("a presentation")
        .doc
        .clone();
    let edit = pb::EditPresentation {
        id: p.id.clone(),
        base_revision: 1,
        ops: vec![pb::PresentationOp {
            op: Some(pb::presentation_op::Op::SetName(format!("{} (2)", p.name))),
        }],
        ..Default::default()
    };
    lib2.apply_presentation(&edit).expect("edit");
    let t = Instant::now();
    index.search(&lib2, &q("besar setia"));
    println!("after one edit: {:.2} ms", ms(t));

    let t = Instant::now();
    let n: usize = model
        .presentations
        .iter()
        .map(|p| fold(&p.name).len())
        .sum();
    println!(
        "folding the {} titles: {:.2} ms ({n} bytes)",
        model.presentations.len(),
        ms(t)
    );
}

fn ms(t: Instant) -> f64 {
    t.elapsed().as_secs_f64() * 1e3
}
