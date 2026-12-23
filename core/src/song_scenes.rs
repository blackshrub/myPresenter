//! The church's own loops for a song: "motion-<title>-verse.mp4" (and -chorus, -bridge) among its
//! backgrounds. Never interpret a song title or a preview token as a path.
use engine::song_motion::Cue;
use std::{
    collections::HashMap,
    path::Path,
    sync::{LazyLock, RwLock},
};

static SCENES: LazyLock<RwLock<HashMap<String, String>>> = LazyLock::new(Default::default);

pub fn slug(title: &str) -> String {
    title
        .to_lowercase()
        .split(|c: char| !c.is_alphanumeric())
        .filter(|w| !w.is_empty())
        .collect::<Vec<_>>()
        .join("-")
        .chars()
        .take(80)
        .collect()
}

pub fn register(path: &Path) {
    let Some(file) = path.file_name().and_then(|v| v.to_str()) else {
        return;
    };
    let Some(key) = file
        .strip_prefix("motion-")
        .and_then(|f| f.strip_suffix(".mp4"))
    else {
        return;
    };
    if !key.is_empty() && key.chars().all(|c| c.is_alphanumeric() || c == '-') && path.is_file() {
        SCENES
            .write()
            .unwrap()
            .insert(format!("motion:{key}"), path.to_string_lossy().into_owned());
    }
}

pub fn load(imports: &Path) {
    let Ok(files) = imports.join("media/backgrounds").read_dir() else { return };
    for f in files.flatten().filter(|f| f.file_type().is_ok_and(|t| t.is_file())) {
        register(&f.path());
    }
}

/// The church's loop for this part of a song, as its key and file. A correction of the operator wins.
pub fn prepared(title: &str, cue: &Cue) -> Option<(String, String)> {
    pick(&SCENES.read().unwrap(), title, cue)
}

fn pick(scenes: &HashMap<String, String>, title: &str, cue: &Cue) -> Option<(String, String)> {
    if scenes.is_empty() {
        return None;
    }
    let name = slug(title);
    let fallback = if matches!(cue.section, "bridge" | "chorus") { "chorus" } else { "verse" };
    [cue.section, fallback, "verse"].into_iter().find_map(|part| {
        let key = format!("motion:{name}-{part}");
        scenes.get(&key).map(|path| (key, path.clone()))
    })
}

#[test]
fn a_loop_of_the_church_follows_the_title_and_the_part() {
    use engine::song_motion::{Page, plan};
    let scenes = ["verse", "chorus"].map(|part| (format!("motion:bagaikan-bejana-{part}"), format!("/{part}.mp4"))).into();
    let pages = ["Bait", "Reff", "Bridge"].map(|section| Page { section, text: "Hatiku" });
    let cues = plan("Bagaikan Bejana!", &pages, 0);
    let files: Vec<_> = cues.iter().map(|cue| pick(&scenes, "Bagaikan Bejana!", cue).unwrap().1).collect();
    assert_eq!(files, ["/verse.mp4", "/chorus.mp4", "/chorus.mp4"]);
    assert!(pick(&scenes, "../verse.mp4", &cues[0]).is_none());
    assert!(pick(&HashMap::new(), "Bagaikan Bejana!", &cues[0]).is_none());
}
