//! spelling_pass --store <library.db> [--data <dir>] [--keep-names] [--keep-stage-actions]
//!               [--keep-stage-links] [--keep-look-choices] [--keep-bands] [--keep-slide-styles]
//!               [--keep-stage-size] [--keep-stage-fonts] [--keep-playlists] [--record <file.json>]
//!               [--settings <settings.json>] [--write]
//! spelling_pass --store <library.db> --undo <file.json> [--settings <settings.json>] [--write]
//!
//! The one-time pass over a library already in the store, for the cutover. First every presentation
//! goes through the spelling net, and each correction is recorded with its presentation, so the
//! operator can undo it in the app like any other. Then the cutover's own steps (engine::cutover,
//! owner 2026-12-11: one word per kind for its look and its stage layout, rules set once instead of
//! slide by slide): the looks' and stage layouts' names (--keep-names skips them), every slide's
//! stage action out (--keep-stage-actions), stage elements showing a deleted output pointed at the
//! main audience screen (--keep-stage-links). Then the editors' decisions (owner, 2026-12-11, E1 to
//! E6 in docs/ui/decisions-for-owner.md): look choices on slides that repeat the automatic one go
//! (--keep-look-choices), the soft band behind the Broadcast lower third (--keep-bands), one lyric
//! style from the Lirik look on the audience screen (--keep-slide-styles), stage layouts converted to
//! the stage screen's size (--keep-stage-size), Segoe UI Variable for Helvetica Neue in the stage
//! layouts (--keep-stage-fonts). Layout v2: the service playlists become archived rundowns, their
//! sections segments, and the template "Ibadah Minggu" is made (--keep-playlists). The steps are written to a record first (--record,
//! default cutover-<unix s>.json beside the store), then saved in one transaction; `--undo <record>`
//! puts them back. This computer's settings.json (--settings, default beside the store) follows the
//! renames. Without --write it only counts what it would change. The core must not be running: it
//! holds the store's lock. `--data` is the folder with spelling/ and bibles/ (default: data).
//! ProPresenter's own files are never touched.
use engine::cutover::{self, Step};
use engine::model::Library;
use engine::store::Store;
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};

fn fail(m: String) -> ! {
    eprintln!("{m}");
    std::process::exit(1)
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| a.iter().position(|x| x == name).and_then(|i| a.get(i + 1)).cloned();
    let flag = |name: &str| a.iter().any(|x| x == name);
    let Some(store_path) = opt("--store") else {
        eprintln!("usage: spelling_pass --store <library.db> [--data <dir>] [--write] (see the file's header)");
        std::process::exit(2);
    };
    let write = flag("--write");
    let data = PathBuf::from(opt("--data").unwrap_or_else(|| "data".into()));
    let settings = opt("--settings").map(PathBuf::from).unwrap_or_else(|| Path::new(&store_path).with_file_name("settings.json"));
    let mut store = engine::store::SqliteStore::open(Path::new(&store_path)).unwrap_or_else(|e| fail(format!("{store_path}: {e} (is the core running?)")));
    let mut lib = store.load().unwrap_or_else(|e| fail(format!("load: {e}")));
    let before = lib.clone();
    let done = if write { ", written" } else { " (nothing written; add --write)" };

    if let Some(path) = opt("--undo") {
        let json = std::fs::read(&path).unwrap_or_else(|e| fail(format!("{path}: {e}")));
        let steps: Vec<Step> = serde_json::from_slice(&json).unwrap_or_else(|e| fail(format!("{path}: {e}")));
        cutover::undo(&mut lib, &steps).unwrap_or_else(|e| fail(format!("undo: {e}")));
        let n = save(&mut store, &before, &lib, write);
        if write {
            let (looks, stage) = cutover::renames(&steps);
            let back = |l: Vec<(String, String)>| l.into_iter().rev().map(|(f, t)| (t, f)).collect::<Vec<_>>();
            follow_settings(&settings, &back(looks), &back(stage));
        }
        println!("put back from {path}: {} steps, {n} presentations and the rest of the library{done}", steps.len());
        return;
    }

    let house = engine::spelling::House::load(&data).unwrap_or_else(|e| fail(format!("spelling data in {}: {e}", data.display())));
    let bibles: Vec<engine::bible::Bible> = ["TB", "TB2", "BIMK"]
        .iter()
        .filter_map(|b| std::fs::read_to_string(data.join(format!("bibles/{b}.json"))).ok())
        .filter_map(|j| serde_json::from_str(&j).ok())
        .collect();
    let refs: Vec<&engine::bible::Bible> = bibles.iter().collect();
    let net = engine::spelling::net::Net::new(house, &lib);
    let (mut docs, mut total) = (0, 0);
    let mut by_rule: BTreeMap<String, usize> = BTreeMap::new();
    for p in &mut lib.presentations {
        let made = engine::spelling::net::correct_presentation(&net, p, &refs);
        if made.is_empty() {
            continue;
        }
        docs += 1;
        total += made.len();
        for c in &made {
            *by_rule.entry(c.rule.clone()).or_default() += 1;
        }
        if write {
            store.save_presentation(p).unwrap_or_else(|e| fail(format!("save {}: {e}", p.name)));
        }
    }
    for (rule, n) in &by_rule {
        println!("{n:6}  {rule}");
    }
    println!("{total} corrections in {docs} of {} presentations{}", lib.presentations.len(), if write { ", written with their record" } else { done });

    let corrected = lib.clone();
    let mut steps = Vec::new();
    if !flag("--keep-names") {
        steps.extend(cutover::names(&mut lib).unwrap_or_else(|e| fail(format!("names: {e}"))));
    }
    if !flag("--keep-stage-actions") {
        steps.extend(cutover::strip_stage_actions(&mut lib));
    }
    if !flag("--keep-stage-links") {
        steps.extend(cutover::relink(&mut lib));
    }
    if !flag("--keep-look-choices") {
        steps.extend(cutover::repeated_looks(&mut lib));
    }
    if !flag("--keep-bands") {
        steps.extend(cutover::soft_band(&mut lib));
    }
    if !flag("--keep-slide-styles") {
        steps.extend(cutover::one_style(&mut lib));
    }
    if !flag("--keep-stage-size") {
        steps.extend(cutover::projector_layouts(&mut lib));
    }
    if !flag("--keep-stage-fonts") {
        steps.extend(cutover::stage_fonts(&mut lib));
    }
    if !flag("--keep-playlists") {
        steps.extend(cutover::rundowns(&mut lib));
    }
    for step in &steps {
        println!("{}", describe(step, &lib));
    }
    if write && !steps.is_empty() {
        // the record first: whatever happens next, what the steps changed can be put back
        let record = opt("--record").map(PathBuf::from).unwrap_or_else(|| {
            let secs = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
            Path::new(&store_path).with_file_name(format!("cutover-{secs}.json"))
        });
        std::fs::write(&record, serde_json::to_vec_pretty(&steps).expect("record")).unwrap_or_else(|e| fail(format!("{}: {e}", record.display())));
        println!("record: {}", record.display());
    }
    let n = save(&mut store, &corrected, &lib, write);
    if write {
        let (looks, stage) = cutover::renames(&steps);
        follow_settings(&settings, &looks, &stage);
    }
    println!("cutover steps: {} steps, {n} presentations and the rest of the library{done}", steps.len());
}

/// One line for the operator who runs the pass.
fn describe(step: &Step, lib: &Library) -> String {
    let screen = |id: &str| lib.screens.iter().find(|s| s.id == id).map_or(id.to_owned(), |s| s.name.clone());
    match step {
        Step::RenameLook { from, to } => format!("look {from} -> {to}"),
        Step::CopyLook { from, to } => format!("look {to}: a new copy of {from}"),
        Step::RepointLook { from, to, slides } => format!("look {from} -> {to} on {} slides of the PPT library", slides.len()),
        Step::ArchiveLook { name } => format!("look {name} archived (no slide uses it)"),
        Step::RemoveActions { actions } => {
            let mut slides: Vec<(&str, &str)> = actions.iter().map(|a| (a.presentation_id.as_str(), a.slide_id.as_str())).collect();
            slides.dedup();
            let mut docs: Vec<&str> = slides.iter().map(|s| s.0).collect();
            docs.dedup();
            let mut kinds: BTreeMap<String, usize> = BTreeMap::new();
            for a in actions {
                let k = match &a.action {
                    engine::model::Action::StageLayout { .. } => "stage layout".to_owned(),
                    engine::model::Action::AudienceLook { name } => format!("look {name}"),
                    other => format!("{other:?}"),
                };
                *kinds.entry(k).or_default() += 1;
            }
            format!("actions taken out of {} slides in {} presentations: {kinds:?}", slides.len(), docs.len())
        }
        Step::RenameStageLayout { from, to } => format!("stage layout {from} -> {to}"),
        Step::CopyStageLayout { from, to } => format!("stage layout {to}: a new copy of {from}"),
        Step::RemoveRepeatedLooks { actions } => {
            let mut slides: Vec<(&str, &str)> = actions.iter().map(|a| (a.presentation_id.as_str(), a.slide_id.as_str())).collect();
            slides.dedup();
            let mut docs: Vec<&str> = slides.iter().map(|s| s.0).collect();
            docs.dedup();
            let mut looks: BTreeMap<&str, usize> = BTreeMap::new();
            for a in actions {
                if let engine::model::Action::AudienceLook { name } = &a.action {
                    *looks.entry(name.as_str()).or_default() += 1;
                }
            }
            let (mut kept, mut blank) = (0, 0);
            for p in &lib.presentations {
                for s in p.groups.iter().flat_map(|g| &g.slides).filter(|s| s.actions.iter().any(|a| matches!(a, engine::model::Action::AudienceLook { .. }))) {
                    if engine::kind::kind(p, s).is_some() { kept += 1 } else { blank += 1 }
                }
            }
            format!("look choices that repeat the automatic look taken out of {} slides in {} presentations ({looks:?}); {kept} slides keep a look of their own, and {blank} slides without text or picture keep theirs", slides.len(), docs.len())
        }
        Step::SetTemplate { look, screen_id, after, .. } => match after.as_ref().and_then(|t| t.elements.first()) {
            Some(engine::model::Element::Text(t)) => format!("look {look} on {}: one text style, {} {} capitals, at {:?}", screen(screen_id), t.font, t.size, t.rect),
            _ => format!("look {look} on {}: as each slide is designed", screen(screen_id)),
        },
        Step::SetBand { look, screen_id, after, .. } => format!("look {look} on {}: band {after:?}", screen(screen_id)),
        Step::ResizeStageLayout { before, to } => format!("stage layout {}: {} x {} -> {} x {} ({} elements)", before.name, before.size[0], before.size[1], to[0], to[1], before.elements.len()),
        Step::ReplaceFont { layout, elements, from, to } => format!("stage layout {layout}: {from} -> {to} in {} elements", elements.len()),
        Step::Rundowns { playlists, rundowns, template } => {
            let made: Vec<&engine::model::Rundown> = lib.rundowns.iter().filter(|r| rundowns.contains(&r.id)).collect();
            let segments: usize = made.iter().map(|r| r.segments.len()).sum();
            let items: usize = made.iter().flat_map(|r| &r.segments).map(|s| s.after.len()).sum();
            format!(
                "{} top-level playlists -> {} archived rundowns with {segments} segments and {items} items; template {}",
                playlists.len(),
                made.len(),
                if template.is_some() { "\"Ibadah Minggu\" made (six empty segments)" } else { "\"Ibadah Minggu\" was there" }
            )
        }
        Step::Relink { links } => links.iter().map(|l| format!("stage layout {} showed output {}, which is not in the library: now {}", l.layout, l.from, screen(&l.to))).collect::<Vec<_>>().join("\n"),
    }
}

/// Saves the presentations that differ from `before`, and the rest of the library, in one
/// transaction; returns how many presentations.
fn save(store: &mut engine::store::SqliteStore, before: &Library, lib: &Library, write: bool) -> usize {
    let docs: Vec<&engine::model::Presentation> = lib
        .presentations
        .iter()
        .zip(&before.presentations)
        .filter(|(a, b)| serde_json::to_value(a).ok() != serde_json::to_value(b).ok())
        .map(|(a, _)| a)
        .collect();
    if write {
        store.save_all(&docs, Some(lib)).unwrap_or_else(|e| fail(format!("save: {e}")));
    }
    docs.len()
}

/// This computer's automatic choices (settings.json auto.looks, auto.stage_layouts) follow renamed
/// looks and stage layouts. A missing file is left alone.
fn follow_settings(path: &Path, looks: &[(String, String)], stage: &[(String, String)]) {
    let Ok(bytes) = std::fs::read(path) else { return };
    let Ok(mut v) = serde_json::from_slice::<serde_json::Value>(&bytes) else {
        return eprintln!("{}: not JSON, left as it is", path.display());
    };
    let rename = |x: &mut serde_json::Value, list: &[(String, String)]| {
        for (from, to) in list {
            if x.as_str() == Some(from) {
                *x = to.clone().into();
            }
        }
    };
    let mut hit = false;
    if let Some(m) = v.pointer_mut("/auto/looks").and_then(|m| m.as_object_mut()) {
        for x in m.values_mut() {
            let was = x.clone();
            rename(x, looks);
            hit |= *x != was;
        }
    }
    if let Some(m) = v.pointer_mut("/auto/stage_layouts").and_then(|m| m.as_object_mut()) {
        for x in m.values_mut().filter_map(|k| k.as_object_mut()).flat_map(|k| k.values_mut()) {
            let was = x.clone();
            rename(x, stage);
            hit |= *x != was;
        }
    }
    if hit {
        std::fs::write(path, serde_json::to_vec_pretty(&v).expect("settings")).unwrap_or_else(|e| fail(format!("{}: {e}", path.display())));
        println!("settings: {} follows the renames", path.display());
    }
}
