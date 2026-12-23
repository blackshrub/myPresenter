//! Imports a real library (pp_import's JSON) into each store backend and measures what decides the
//! choice: cold and warm load, saving one presentation or playlist, search latency, size on disk,
//! round-trip fidelity, and a kill-during-write loop. Runs the same on the server and the church PC.
//!
//! Usage: store_check <library.json> [--backend sqlite|turso|redb|files|all] [--dir <dir>] [--kills <n>]

mod files_store;
mod mem_search;
mod redb_store;
#[cfg(feature = "turso")]
mod turso_store;

use engine::model::Library;
use engine::store::{check, slide_text, Result, SqliteStore, Store, Tree};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::Instant;

const BACKENDS: [&str; 4] = ["sqlite", "turso", "redb", "files"];

fn open(backend: &str, path: &Path) -> Result<Box<dyn Store>> {
    Ok(match backend {
        "sqlite" => Box::new(SqliteStore::open(path)?),
        #[cfg(feature = "turso")]
        "turso" => Box::new(turso_store::TursoStore::open(path)?),
        "redb" => Box::new(redb_store::RedbStore::open(path)?),
        "files" => Box::new(files_store::FilesStore::open(path)?),
        _ => return Err(format!("unknown backend {backend}").into()),
    })
}

fn store_path(dir: &Path, backend: &str) -> PathBuf {
    match backend {
        "sqlite" => dir.join("sqlite").join("library.db"),
        "turso" => dir.join("turso").join("library.db"),
        "redb" => dir.join("redb").join("library.redb"),
        _ => dir.join("files"),
    }
}

fn ms(t: Instant) -> f64 {
    t.elapsed().as_secs_f64() * 1000.0
}

fn pct(v: &mut [f64], p: f64) -> f64 {
    v.sort_by(f64::total_cmp);
    v[((v.len() - 1) as f64 * p).round() as usize]
}

fn files_under(dir: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    for e in std::fs::read_dir(dir).into_iter().flatten().flatten() {
        let p = e.path();
        if p.is_dir() { out.extend(files_under(&p)) } else { out.push(p) }
    }
    out
}

/// Evicts the store's files from the OS page cache, so the next open reads the disk.
#[cfg(unix)]
fn drop_cache(dir: &Path) -> &'static str {
    use std::os::fd::AsRawFd;
    for f in files_under(dir) {
        if let Ok(file) = std::fs::File::open(&f) {
            unsafe { libc::posix_fadvise(file.as_raw_fd(), 0, 0, libc::POSIX_FADV_DONTNEED) };
        }
    }
    "page cache dropped"
}

#[cfg(not(unix))]
fn drop_cache(_: &Path) -> &'static str {
    "page cache NOT dropped: reboot first for a cold number"
}

/// Search queries taken from the library itself: two consecutive lyric words from every 50th
/// presentation (the source must be among the hits), plus three-letter prefixes and title words.
fn queries(lib: &Library) -> Vec<(String, Option<String>)> {
    let words = |s: &str| s.split(|c: char| !c.is_alphanumeric()).filter(|w| w.chars().count() >= 4).map(str::to_lowercase).collect::<Vec<_>>();
    let mut out = Vec::new();
    for p in lib.presentations.iter().step_by(50) {
        let w = words(&slide_text(p));
        if w.len() >= 2 {
            let i = w.len() / 2;
            out.push((format!("{} {}", w[i - 1], w[i]), Some(p.id.clone())));
            out.push((w[i].chars().take(3).collect(), None));
        }
        if let Some(t) = words(&p.name).first() {
            out.push((t.clone(), Some(p.id.clone())));
        }
    }
    out
}

struct Row {
    backend: &'static str,
    import_ms: f64,
    cold_open_ms: f64,
    cold_load_ms: f64,
    warm_ms: f64,
    save_p50: f64,
    save_p99: f64,
    save_max: f64,
    playlist_p50: f64,
    search_p50: f64,
    search_max: f64,
    found: String,
    verify_ms: f64,
    bytes: u64,
    fidelity: bool,
    crash: String,
}

fn measure(backend: &'static str, dir: &Path, lib: &Library, lib_json: &[u8], kills: u32) -> Result<Row> {
    let path = store_path(dir, backend);
    let root = if backend == "files" { path.clone() } else { path.parent().unwrap().to_owned() };
    let _ = std::fs::remove_dir_all(&root);
    std::fs::create_dir_all(&root)?;

    let t = Instant::now();
    open(backend, &path)?.import(lib)?;
    let import_ms = ms(t);

    let cache = drop_cache(&root);
    let t = Instant::now();
    let store = open(backend, &path)?;
    let cold_open_ms = ms(t);
    let t = Instant::now();
    let loaded = store.load()?;
    let cold_load_ms = ms(t);
    let fidelity = serde_json::to_vec(&loaded)? == lib_json;
    println!("{backend}: import {import_ms:.0} ms, cold open {cold_open_ms:.1} ms + load {cold_load_ms:.1} ms ({cache}), round trip equal: {fidelity}");
    drop(store);

    let mut warm: Vec<f64> = (0..5)
        .map(|_| {
            let t = Instant::now();
            open(backend, &path).and_then(|s| s.load()).map(|_| ms(t))
        })
        .collect::<Result<_>>()?;
    let warm_ms = pct(&mut warm, 0.5);

    let mut store = open(backend, &path)?;
    let mut by_size: Vec<_> = loaded.presentations.iter().filter(|p| p.library == "Song").map(|p| (serde_json::to_vec(p).map_or(0, |v| v.len()), p)).collect();
    by_size.sort_by_key(|x| x.0);
    let (size, song) = by_size[by_size.len() / 2];
    let mut edited = song.clone();
    let mut saves = Vec::new();
    for i in 0..200 {
        edited.name = format!("{} {i}", song.name);
        let t = Instant::now();
        store.save_presentation(&edited)?;
        saves.push(ms(t));
    }
    let mut playlist = loaded.playlists[0].clone();
    let mut pl_saves = Vec::new();
    for i in 0..50 {
        playlist.name = format!("edit {i}");
        let t = Instant::now();
        store.save_playlist(Tree::Library, &playlist)?;
        pl_saves.push(ms(t));
    }
    println!("{backend}: save one {size}-byte song p50 {:.2} ms, p99 {:.2} ms, max {:.2} ms; playlist p50 {:.2} ms", pct(&mut saves, 0.5), pct(&mut saves, 0.99), pct(&mut saves, 1.0), pct(&mut pl_saves, 0.5));

    let qs = queries(&loaded);
    let (mut lat, mut found, mut expected) = (Vec::new(), 0, 0);
    for (q, want) in &qs {
        for _ in 0..10 {
            let t = Instant::now();
            store.search(q, 50)?;
            lat.push(ms(t));
        }
        if let Some(id) = want {
            expected += 1;
            found += store.search(q, 5000)?.iter().any(|h| &h.id == id) as usize;
        }
    }
    let t = Instant::now();
    store.verify()?;
    let verify_ms = ms(t);
    let base = store.load()?;
    drop(store);
    let bytes = files_under(&root).iter().filter_map(|f| f.metadata().ok()).map(|m| m.len()).sum();
    println!("{backend}: {} queries p50 {:.3} ms, max {:.3} ms, found {found}/{expected}; verify {verify_ms:.0} ms; {:.1} MB on disk", qs.len(), pct(&mut lat, 0.5), pct(&mut lat, 1.0), bytes as f64 / 1e6);

    let crash = if kills == 0 {
        "not run".to_owned()
    } else {
        let exe = std::env::current_exe()?;
        let spawn = |from: u64| Command::new(&exe).args(["--writer", backend]).arg(&path).arg(from.to_string()).stdout(Stdio::piped()).spawn();
        let t = Instant::now();
        match check::crash_loop(&base, kills, &spawn, &|| open(backend, &path)) {
            Ok(r) => format!("{} kills ok ({} hit between commit and ack), {} steps, {:.0} s", r.kills, r.committed_unacked, r.steps, t.elapsed().as_secs_f64()),
            Err(e) => format!("FAILED: {e}"),
        }
    };
    println!("{backend}: crash loop: {crash}");

    Ok(Row {
        backend,
        import_ms,
        cold_open_ms,
        cold_load_ms,
        warm_ms,
        save_p50: pct(&mut saves, 0.5),
        save_p99: pct(&mut saves, 0.99),
        save_max: pct(&mut saves, 1.0),
        playlist_p50: pct(&mut pl_saves, 0.5),
        search_p50: pct(&mut lat, 0.5),
        search_max: pct(&mut lat, 1.0),
        found: format!("{found}/{expected}"),
        verify_ms,
        bytes,
        fidelity,
        crash,
    })
}

/// How the per-presentation document encodes: JSON (what the backends store) against MessagePack.
fn encodings(lib: &Library) -> Result<()> {
    let t = Instant::now();
    let json: Vec<Vec<u8>> = lib.presentations.iter().map(serde_json::to_vec).collect::<std::result::Result<_, _>>()?;
    let json_enc = ms(t);
    let t = Instant::now();
    for d in &json {
        serde_json::from_slice::<engine::model::Presentation>(d)?;
    }
    let json_dec = ms(t);
    let t = Instant::now();
    let mp: Vec<Vec<u8>> = lib.presentations.iter().map(rmp_serde::to_vec_named).collect::<std::result::Result<_, _>>()?;
    let mp_enc = ms(t);
    let t = Instant::now();
    for d in &mp {
        rmp_serde::from_slice::<engine::model::Presentation>(d)?;
    }
    let mp_dec = ms(t);
    let size = |v: &[Vec<u8>]| v.iter().map(Vec::len).sum::<usize>() as f64 / 1e6;
    println!("documents: JSON {:.1} MB, encode {json_enc:.0} ms, decode {json_dec:.0} ms; MessagePack {:.1} MB, encode {mp_enc:.0} ms, decode {mp_dec:.0} ms", size(&json), size(&mp));
    Ok(())
}

fn main() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().map(String::as_str) == Some("--writer") {
        let [_, backend, path, from] = &args[..] else { return Err("usage: --writer <backend> <path> <from>".into()) };
        return check::write_forever(open(backend, Path::new(path))?, from.parse()?);
    }
    let flag = |name: &str| args.iter().position(|a| a == name).and_then(|i| args.get(i + 1)).cloned();
    let json_path = args.first().filter(|a| !a.starts_with("--")).ok_or("usage: store_check <library.json> [--backend sqlite|turso|redb|files|all] [--dir <dir>] [--kills <n>]")?;
    let dir = flag("--dir").map(PathBuf::from).unwrap_or_else(|| std::env::temp_dir().join("myp-store-check"));
    let kills: u32 = flag("--kills").map_or(Ok(100), |k| k.parse())?;
    let backends: Vec<&'static str> = match flag("--backend").as_deref() {
        None | Some("all") => BACKENDS.to_vec(),
        Some(b) => vec![*BACKENDS.iter().find(|x| **x == b).ok_or("unknown backend")?],
    };

    let t = Instant::now();
    let bytes = std::fs::read(json_path)?;
    let lib: Library = serde_json::from_slice(&bytes)?;
    let lib_json = serde_json::to_vec(&lib)?;
    println!("{json_path}: {:.1} MB, {} presentations, parsed in {:.0} ms; store dir {}", bytes.len() as f64 / 1e6, lib.presentations.len(), ms(t), dir.display());
    encodings(&lib)?;

    let rows: Vec<Row> = backends.iter().map(|b| measure(b, &dir, &lib, &lib_json, kills)).collect::<Result<_>>()?;
    println!("\n| backend | import | cold open+load | warm open+load | save song p50/p99/max | save playlist p50 | search p50/max | found | verify | size | round trip | crash loop |");
    println!("|---|---|---|---|---|---|---|---|---|---|---|---|");
    for r in &rows {
        println!(
            "| {} | {:.0} ms | {:.0} + {:.0} ms | {:.0} ms | {:.2} / {:.2} / {:.2} ms | {:.2} ms | {:.3} / {:.3} ms | {} | {:.0} ms | {:.1} MB | {} | {} |",
            r.backend, r.import_ms, r.cold_open_ms, r.cold_load_ms, r.warm_ms, r.save_p50, r.save_p99, r.save_max, r.playlist_p50, r.search_p50, r.search_max, r.found, r.verify_ms, r.bytes as f64 / 1e6, if r.fidelity { "equal" } else { "DIFFERS" }, r.crash
        );
    }
    if rows.iter().any(|r| !r.fidelity || r.crash.starts_with("FAILED")) {
        return Err("a backend lost data".into());
    }
    Ok(())
}
