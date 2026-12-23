//! Only the URLs and digests ship. A file can request a typeface, never a
//! download location. Register verified faces on this import's renderer only.
use super::*;
use sha2::{Digest, Sha256};
use std::collections::BTreeSet;
use std::time::{Duration, Instant};

const CATALOG: &str = include_str!("../../../assets/fonts/pptx.json");
const MAX_FACE: u64 = 6 << 20;

#[derive(serde::Deserialize)]
struct Face {
    family: &'static str,
    styles: Vec<&'static str>,
    sha256: &'static str,
    url: &'static str,
}

pub(super) fn alternative(name: &str) -> Option<&'static str> {
    match name.to_ascii_lowercase().as_str() {
        "calibri" => Some("Carlito"),
        "cambria" => Some("Caladea"),
        "arial" => Some("Arimo"),
        "times new roman" => Some("Tinos"),
        "courier new" => Some("Cousine"),
        _ => None,
    }
}

fn select<'a>(catalog: &'a [Face], name: &str, bold: bool, italic: bool) -> Option<&'a Face> {
    let name = alternative(name).unwrap_or(name);
    let style = match (bold, italic) {
        (false, false) => "regular",
        (true, false) => "bold",
        (false, true) => "italic",
        (true, true) => "boldItalic",
    };
    catalog.iter().find(|f| f.family.eq_ignore_ascii_case(name) && f.styles.contains(&style))
        .or_else(|| catalog.iter().find(|f| f.family.eq_ignore_ascii_case(name) && f.styles.contains(&"regular")))
}

fn verified(dir: &Path, face: &Face, download: impl FnOnce() -> Option<Vec<u8>>) -> Option<Vec<u8>> {
    let matches = |data: &[u8]| format!("{:x}", Sha256::digest(data)) == face.sha256;
    let path = dir.join(format!("{}.ttf", face.sha256));
    if std::fs::symlink_metadata(&path).is_ok_and(|m| m.is_file() && m.len() <= MAX_FACE)
        && let Ok(data) = std::fs::read(&path) && matches(&data) {
        return Some(data);
    }
    let data = download()?;
    if !matches(&data) { return None; }
    // Reuse on the next import, including offline. A full or read-only cache
    // must not invalidate a successful download or expose a partial file.
    if std::fs::create_dir_all(dir).is_ok() {
        let temp = dir.join(format!("{:016x}.tmp", unique(face.sha256, data.len())));
        if std::fs::write(&temp, &data).is_err() || std::fs::rename(&temp, &path).is_err() {
            let _ = std::fs::remove_file(temp);
        }
    }
    Some(data)
}

pub(super) fn resolve(
    dir: &Path,
    deck: &mut engine::import::pptx::Deck,
    missing: &mut Vec<MissingFont>,
    r: &mut renderer::Renderer,
    progress: Option<&DeckUpdates>,
) {
    let Ok(catalog) = serde_json::from_str::<Vec<Face>>(CATALOG) else { return };
    let names: BTreeSet<_> = missing.iter().map(|f| f.family.as_str()).collect();
    let mut wanted = BTreeMap::new();
    for page in &deck.slides {
        let single=page.slide.elements.iter().filter_map(|e|if let Element::Text(t)=e{Some(t)}else{None});
        for t in single.chain(page.rich.values().flatten().flatten()) {
            if !t.text.trim().is_empty() && names.contains(t.font.as_str())
                && let Some(face) = select(&catalog, &t.font, t.bold, t.italic)
                && !r.has_font(face.family) {
                wanted.insert(face.url, face);
            }
        }
    }
    let deadline = Instant::now() + Duration::from_secs(15);
    let mut failures = 0;
    let mut failed = BTreeSet::new();
    let mut downloading = false;
    for face in wanted.values() {
        let data = verified(dir, face, || {
            let progress = progress?; // preview only uses previously cached faces
            // Retry a transient network failure once within the same budget.
            // Always check cached faces, even after the network budget expires.
            for _ in 0..2 {
                let remaining = deadline.checked_duration_since(Instant::now())?;
                if failures >= 2 { break; }
                downloading = true;
                progress.report(Phase::Downloading, face.family, 0, 0);
                let result = super::import_agent().get(face.url).config()
                    .https_only(true)
                    .timeout_connect(Some(Duration::from_secs(2)))
                    .timeout_global(Some(remaining.min(Duration::from_secs(6))))
                    .build().call().and_then(|mut response|
                        response.body_mut().with_config().limit(MAX_FACE).read_to_vec());
                match result {
                    Ok(data) => { failures = 0; return Some(data); }
                    Err(ureq::Error::StatusCode(400..=499)) => break,
                    Err(_) => failures += 1,
                }
            }
            None
        });
        match data {
            Some(data) => r.add_font(data),
            None => { failed.insert(face.family.to_ascii_lowercase()); }
        }
    }
    if downloading && let Some(progress) = progress { progress.report(Phase::Checking, "", 0, 0); }
    // A substitute and a partially loaded family both warrant review.
    missing.retain(|f| failed.contains(&f.family.to_ascii_lowercase()) || !r.has_font(&f.family));
    let fallbacks: BTreeMap<_, _> = missing.iter().filter_map(|font| {
        let name = alternative(&font.family)?;
        r.has_font(name).then_some((font.family.as_str(), name))
    }).collect();
    // Keep the original name for review. Only the temporary drawing model
    // gets a fallback. Corrections are replayed on the untouched source.
    for page in &mut deck.slides {
        let single = page.slide.elements.iter_mut().filter_map(|e| match e {
            Element::Text(t) => Some(t),
            _ => None,
        });
        for t in single.chain(page.rich.values_mut().flatten().flatten()) {
            if let Some(name) = fallbacks.get(t.font.as_str()) {
                t.font.push_str(", ");
                t.font.push_str(name);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pinned_catalog_matches_only_known_families_and_the_used_face() {
        let catalog: Vec<Face> = serde_json::from_str(CATALOG).unwrap();
        let mut styles = BTreeSet::new();
        for face in &catalog {
            assert!(face.url.starts_with("https://raw.githubusercontent.com/") && face.url.ends_with(".ttf"));
            assert_eq!(face.sha256.len(), 64);
            assert!(face.sha256.bytes().all(|b| b.is_ascii_hexdigit()));
            for s in &face.styles { assert!(styles.insert((face.family, *s))); }
        }
        assert!(select(&catalog, "https://example.com/Oswald", false, false).is_none());
        assert!(select(&catalog, "Aptos", false, false).is_none());
        assert_eq!(select(&catalog, "CALIBRI", true, true).unwrap().family, "Carlito");
        assert!(select(&catalog, "Poppins", true, false).unwrap().url.ends_with("-Bold.ttf"));
        assert_eq!(select(&catalog, "Oswald", true, false).unwrap().url,
                   select(&catalog, "oswald", false, false).unwrap().url);
    }

    #[test]
    fn cache_is_verified_offline_and_rejects_corrupt_downloads() {
        let dir = std::env::temp_dir().join(format!("font-test-{}", unique("font", 0)));
        let face = Face { family: "Test", styles: vec![], url: "",
            sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" };
        assert!(verified(&dir, &face, || None).is_none());
        assert!(verified(&dir, &face, || Some(b"bad".to_vec())).is_none());
        assert!(!dir.exists());
        let load = || Some(b"abc".to_vec());
        assert_eq!(verified(&dir, &face, load), load());
        assert_eq!(verified(&dir, &face, || panic!("network on cache hit")), load());
        std::fs::write(dir.join(format!("{}.ttf", face.sha256)), b"bad").unwrap();
        assert!(verified(&dir, &face, || None).is_none());
        assert_eq!(verified(&dir, &face, load), load());
        assert_eq!(verified(&dir, &face, || None), load());
        std::fs::remove_dir_all(dir).unwrap();
    }
}
