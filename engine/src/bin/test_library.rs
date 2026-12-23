//! test_library --propresenter <ProPresenter folder | library.json> --store <new library.db>
//! test_library --store <library.db> --out <file.db>
//!
//! The copy of the church library that testers can open at first run (owner, 2026-12-11; made by the
//! test-library workflow on the church PC). The first form imports a ProPresenter folder into a new
//! store; then spelling_pass --write runs the cutover on it. The second form adds the sample rundown
//! "Contoh: Ibadah Minggu" from the template, filled from the IBADAH playlist by kind, prints what the
//! library holds and the size of the media it names, and writes a single-file copy to `--out`.
//! ProPresenter's files are only read; the store must be a copy, never this computer's library.
use engine::cutover::{SUNDAY, SUNDAY_SEGMENTS};
use engine::kind::{kind, Kind};
use engine::model::{Item, Library, PlaylistItem, Rundown, RundownSegment};
use engine::store::{SqliteStore, Store};
use std::collections::BTreeSet;
use std::path::Path;

fn fail(m: String) -> ! {
    eprintln!("{m}");
    std::process::exit(1)
}

const SAMPLE: &str = "Contoh: Ibadah Minggu";

/// The sample rundown: the template's six segments, the IBADAH playlist's items by kind (lyrics and
/// readings to Praise & Worship, decks to Firman, pictures and videos to Pengumuman), nothing else.
fn sample(lib: &Library) -> Result<Rundown, String> {
    let t = lib.templates.iter().find(|t| t.name == SUNDAY).ok_or(format!("no template {SUNDAY}: run spelling_pass --write first"))?;
    let ibadah = lib
        .rundowns
        .iter()
        .find(|r| r.name.eq_ignore_ascii_case("ibadah"))
        .or_else(|| lib.rundowns.iter().find(|r| r.name.to_lowercase().contains("ibadah")))
        .ok_or("no rundown from the IBADAH playlist")?;
    let segment = |name: &str| SUNDAY_SEGMENTS.iter().position(|(n, _)| *n == name).expect("a Sunday segment");
    let mut segments: Vec<RundownSegment> = t.segments.iter().map(|s| RundownSegment { id: s.id.clone(), name: s.name.clone(), receives: s.receives, ..Default::default() }).collect();
    for (n, it) in ibadah.segments.iter().flat_map(|s| s.before.iter().chain(&s.after)).enumerate() {
        let to = match &it.kind {
            PlaylistItem::Media { .. } => segment("Pengumuman"),
            PlaylistItem::Presentation { presentation_id: Some(id), .. } => {
                let Some(p) = lib.presentations.iter().find(|p| &p.id == id) else { continue };
                let mut count = [0usize; 4];
                for s in p.groups.iter().flat_map(|g| &g.slides) {
                    if let Some(k) = kind(p, s) {
                        count[k as usize] += 1;
                    }
                }
                match (0..4).max_by_key(|&k| count[k]).filter(|&k| count[k] > 0) {
                    Some(k) if k == Kind::Presentation as usize => segment("Firman"),
                    Some(k) if k == Kind::FullPicture as usize => segment("Pengumuman"),
                    Some(_) => segment("Praise & Worship"),
                    None => continue,
                }
            }
            _ => continue,
        };
        segments[to].after.push(Item { id: format!("contoh-ibadah-minggu-i{n}"), ..it.clone() });
    }
    Ok(Rundown { id: "contoh-ibadah-minggu".into(), name: SAMPLE.into(), template_id: Some(t.id.clone()), segments, progress: engine::model::Progress { run: 1, ..Default::default() }, ..Default::default() })
}

/// Every existing file the library names (any string field that is a path to one), and their bytes.
fn media(lib: &Library) -> (usize, u64) {
    fn walk(v: &serde_json::Value, out: &mut BTreeSet<String>) {
        match v {
            serde_json::Value::String(s) if s.len() > 3 && Path::new(s).is_file() => {
                out.insert(s.clone());
            }
            serde_json::Value::Array(a) => a.iter().for_each(|v| walk(v, out)),
            serde_json::Value::Object(o) => o.values().for_each(|v| walk(v, out)),
            _ => {}
        }
    }
    let mut files = BTreeSet::new();
    walk(&serde_json::to_value(lib).expect("library as JSON"), &mut files);
    let bytes = files.iter().filter_map(|f| std::fs::metadata(f).ok()).map(|m| m.len()).sum();
    (files.len(), bytes)
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| a.iter().position(|x| x == name).and_then(|i| a.get(i + 1)).cloned();
    let Some(store_path) = opt("--store") else { fail("usage: see the header of engine/src/bin/test_library.rs".into()) };
    if let Some(pp) = opt("--propresenter") {
        if Path::new(&store_path).exists() {
            fail(format!("{store_path} exists: the import writes a new store only"));
        }
        // a library JSON (pp_import's) works too, for a trial away from the church PC
        let (lib, skipped): (Library, usize) = if pp.ends_with(".json") {
            let json = std::fs::read(&pp).unwrap_or_else(|e| fail(format!("{pp}: {e}")));
            (serde_json::from_slice(&json).unwrap_or_else(|e| fail(format!("{pp}: {e}"))), 0)
        } else {
            let (lib, report) = engine::import::propresenter::import(Path::new(&pp));
            (lib, report.skipped.len())
        };
        let mut store = SqliteStore::open(Path::new(&store_path)).unwrap_or_else(|e| fail(format!("{store_path}: {e}")));
        store.import(&lib).unwrap_or_else(|e| fail(format!("import: {e}")));
        println!("imported {} presentations ({skipped} files skipped) into {store_path}", lib.presentations.len());
        return;
    }
    let Some(out) = opt("--out") else { fail("--out <file.db> or --propresenter <folder>".into()) };
    let mut store = SqliteStore::open(Path::new(&store_path)).unwrap_or_else(|e| fail(format!("{store_path}: {e}")));
    let mut lib = store.load().unwrap_or_else(|e| fail(format!("load: {e}")));
    let r = sample(&lib).unwrap_or_else(|e| fail(e));
    for s in &r.segments {
        println!("{:4} items  {SAMPLE} / {}", s.after.len(), s.name);
    }
    lib.rundowns.retain(|x| x.id != r.id);
    lib.rundowns.push(r);
    store.save_all(&[], Some(&lib)).unwrap_or_else(|e| fail(format!("save: {e}")));
    let (files, bytes) = media(&lib);
    println!(
        "presentations {}, rundowns {}, templates {}, looks {}, stage layouts {}",
        lib.presentations.len(),
        lib.rundowns.len(),
        lib.templates.len(),
        lib.looks.len(),
        lib.stage_layouts.len()
    );
    println!("media named and on this computer: {files} files, {:.0} MB", bytes as f64 / 1e6);
    // the workflow reads this line: media go along only under about 300 MB (owner, 2026-12-11)
    println!("MEDIA_BYTES={bytes}");
    store.backup_to(Path::new(&out)).unwrap_or_else(|e| fail(format!("{out}: {e}")));
    println!("written {out}");
}
