//! myPlan prepares the public view once. Only slide metadata and bounded
//! media bytes cross machines. Paths, slide IDs and playback are built here.
use super::*;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{fs, io::{self, BufRead, Read, Write}};
use url::Url;

const INVALID: &str = "Canva: transfer";
const LIMIT: u64 = 1536 * 1024 * 1024;

#[derive(Deserialize, Serialize)]
struct Manifest {
    id: String,
    url: String,
    version: Option<u64>,
    #[serde(default)]
    frame_rate: Option<String>,
    name: String,
    review: Vec<u32>,
    // Viewer label, JPEG bytes, small preview bytes, optional MOV bytes.
    slides: Vec<(String, u64, u64, u64)>,
}

pub(super) use api::rundown::prepared_canva as prepared;

/// Run inside a private, empty job directory. The gateway publishes only
/// after the worker exits successfully and the package has a digest.
pub fn prepare_package(link: &str, id: &str, root: &Path, rate: FrameRate, report: fn(u32, u32)) -> Result<serde_json::Value, &'static str> {
    if !prepared(id) { return Err(INVALID); }
    let url = canva::resolve(link)?;
    let capture = canva::capture(&url, id, root, None, rate, &canva::Progress::reporting(report))?;
    let doc = &capture.doc;
    let info = deck_result(doc, 0, vec![]);
    let mut manifest = Manifest {
        id: id.into(), url: url.to_string(), version: canva_sync::saved_version(root, id),
        frame_rate: Some(rate.to_string()),
        name: doc.name.clone(), review: doc.deck.as_ref().unwrap().review_pages.clone(), slides: vec![],
    };
    let mut files = vec![];
    for (index, slide) in doc.groups[0].slides.iter().enumerate() {
        let mut size = |ext: &str| -> Result<u64, &'static str> {
            let path = root.join(format!("{:03}.{ext}", index+1));
            let bytes = path.metadata().map_err(|_| INVALID)?.len();
            if bytes == 0 { return Err(INVALID); }
            files.push(path);
            Ok(bytes)
        };
        manifest.slides.push((slide.label.clone(), size("jpg")?, size("thumb.jpg")?,
            if slide.elements.len() == 2 { size("mov")? } else { 0 }));
    }
    let write = || -> io::Result<()> {
        let mut file = fs::File::create_new(root.join("ready"))?;
        serde_json::to_writer(&mut file, &manifest)?;
        file.write_all(b"\n")?;
        for path in files {
            io::copy(&mut fs::File::open(path)?, &mut file)?;
        }
        file.sync_all()
    };
    write().map_err(|_| INVALID)?;
    Ok(serde_json::json!({
        "name": doc.name, "source": format!("{:x}", Sha256::digest(url.as_str())),
        "version": manifest.version, "pages": info.canva_pages, "clips": info.canva_clips, "review": manifest.review,
    }))
}

enum Target<'a> {
    Plan(&'a str),
    Link(&'a Url, u64, FrameRate),
}

impl Target<'_> {
    fn key(&self) -> String {
        match self {
            Self::Plan(id) => id.to_string(),
            Self::Link(url, version, _) => format!("{:x}-{version}", Sha256::digest(url.as_str())),
        }
    }
}

// Bound every file, and never use a path or a command supplied by a package.
fn receive(mut input: impl Read, size: u64, digest: &str, expected: &Target<'_>, dir: &Path,
           progress: &canva::Progress, permitted: impl Fn() -> bool) -> io::Result<Imported> {
    let bad = || io::Error::new(io::ErrorKind::InvalidData, INVALID);
    if !(1..=LIMIT).contains(&size) || digest.len() != 64 { return Err(bad()); }
    let mut header = vec![];
    // Only the prefix is buffered. Keep the body in the same reader.
    let mut stream = io::BufReader::new(&mut input);
    stream.by_ref().take(32 * 1024).read_until(b'\n', &mut header)?;
    if !header.ends_with(b"\n") { return Err(bad()); }
    let data: Manifest = serde_json::from_slice(&header)?;
    let url = canva::parse(&data.url).map_err(|_| bad())?;
    if url.host_str() != Some("www.canva.com") || !prepared(&data.id) || data.name.is_empty()
        || data.name.chars().count() > 160 || !(1..=250).contains(&data.slides.len())
        || data.review.iter().any(|&i| i == 0 || i as usize > data.slides.len()) { return Err(bad()); }
    // Older workers requested all frames with no booth-specific ceiling.
    let recorded = data.frame_rate.as_deref().unwrap_or("60").parse::<FrameRate>().map_err(|_| bad())?;
    let id = match expected {
        Target::Plan(id) if *id == data.id => data.id,
        Target::Link(link, version, rate) if **link == url && data.version == Some(*version)
            && (recorded.fps().round() >= rate.fps().round() || data.slides.iter().all(|s| s.3 == 0)) =>
            format!("canva-{:016x}", unique("canva", 0)),
        _ => return Err(bad()),
    };
    let mut bytes = header.len() as u64;
    let mut hash = Sha256::new();
    hash.update(&header);
    // Use a new folder on every retry. No partial download changes a live file.
    let out = match expected {
        Target::Plan(_) => dir.join(format!("{id}-{:016x}", unique("canva", 0))),
        Target::Link(..) => dir.join(&id),
    };
    fs::create_dir_all(dir)?;
    fs::create_dir(&out)?;
    let download = || -> io::Result<Imported> {
        let mut slides = vec![];
        let mut buffer = vec![0_u8; 128 * 1024];
        let (mut page, mut step) = (0, 0);
        let total = data.slides.last().and_then(|s| s.0.split('.').next()?.parse::<u64>().ok()).ok_or_else(bad)?;
        if !(1..=150).contains(&total) { return Err(bad()); }
        let mut percent = 0;
        for (index, (label, still, thumb, mov)) in data.slides.into_iter().enumerate() {
            if label == (page+1).to_string() {
                page += 1;
                step = 0;
            } else if page > 0 && step < 32 && label == format!("{page}.{}", step+1) {
                step += 1;
            } else { return Err(bad()); }
            if still == 0 || thumb == 0 || still > 32 << 20 || thumb > 2 << 20 { return Err(bad()); }
            let path = out.join(format!("{:03}.jpg", index+1));
            for (ext, length) in [("jpg", still), ("thumb.jpg", thumb), ("mov", mov)] {
                if length == 0 { continue; }
                if length > size.saturating_sub(bytes) { return Err(bad()); }
                let mut file = fs::File::create_new(path.with_extension(ext))?;
                let mut left = length;
                while left > 0 {
                    let n = buffer.len().min(left as usize);
                    stream.read_exact(&mut buffer[..n])?;
                    hash.update(&buffer[..n]);
                    file.write_all(&buffer[..n])?;
                    bytes += n as u64;
                    left -= n as u64;
                    let done = ((bytes*100/size) as u32).min(99);
                    if done != percent {
                        if !permitted() { return Err(bad()); }
                        percent = done;
                        if matches!(expected, Target::Plan(_)) { progress.transfer(done); }
                    }
                }
            }
            if image::image_dimensions(&path).ok() != Some((WIDTH, 1080)) { return Err(bad()); }
            slides.push(canva::public_slide(&id, index+1, label, &path, mov > 0));
            if matches!(expected, Target::Link(..)) { progress.saved(page, total, slides.len()); }
        }
        if bytes != size || format!("{:x}", hash.finalize()) != digest || !permitted() { return Err(bad()); }
        canva_sync::save_source(&out, &url, &id, data.version, recorded)?;
        Ok(canva::public_deck(&id, data.name, slides, data.review))
    };
    let result = download();
    if result.is_err() { let _ = fs::remove_dir_all(&out); }
    result
}

fn download(access: &crate::remote::Access, dir: &Path, target: Target<'_>, progress: &canva::Progress) -> Option<Imported> {
    let key = target.key();
    let (mut endpoint, token) = access.canva_endpoint()?;
    endpoint.path_segments_mut().ok()?.push(&key);
    let reply = super::import_agent().get(endpoint.as_str()).config()
        .timeout_connect(Some(std::time::Duration::from_secs(4)))
        .timeout_global(Some(std::time::Duration::from_secs(300))).build()
        .header("Authorization", &format!("Bearer {token}")).call().ok()?;
    if reply.status().as_u16() != 200 { return None; }
    let size = reply.headers().get("Content-Length")?.to_str().ok()?.parse().ok()?;
    let digest = reply.headers().get("X-Canva-SHA256")?.to_str().ok()?.to_owned();
    receive(reply.into_body().into_reader(), size, &digest, &target, dir, progress, || {
        access.canva_endpoint().is_some_and(|(_, current)| current == token)
    }).ok()
}

pub(super) fn cached(access: &crate::remote::Access, dir: &Path, link: &mut canva_sync::PublicLink, rate: FrameRate, progress: &canva::Progress) -> Option<Imported> {
    // Never use a server copy unless Canva confirms the exact public revision.
    access.canva_endpoint()?;
    let version = link.version()?;
    download(access, dir, Target::Link(&link.url, version, rate), progress)
}

pub(super) fn fetch(queue: &Sender<(api::Command, api::Reply)>, dir: &Path, id: &str,
                    access: &crate::remote::Access, progress: &canva::Progress) -> Result<pb::DeckImported, String> {
    let imported = download(access, dir, Target::Plan(id), progress).ok_or(INVALID)?;
    let out = folder(dir, &imported.doc).ok_or(INVALID)?.to_owned();
    let result = save_deck(queue, imported, 0)?;
    canva_sync::register_link(access, &out, id);
    Ok(result)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn transfer_binds_the_revision_and_never_exposes_a_partial_deck() {
        let id = "canva-p0123456789abcdef0123456789abcdef";
        let url = canva::parse("https://www.canva.com/design/abc_1/x-A/view").unwrap();
        let dir = std::env::temp_dir().join(format!("mp-canva-{}", api::new_token()));
        fs::create_dir(&dir).unwrap();
        let mut jpeg = Vec::new();
        image::codecs::jpeg::JpegEncoder::new(&mut jpeg)
            .encode_image(&image::RgbImage::new(WIDTH, 1080)).unwrap();
        let manifest = Manifest {
            id: id.into(), url: url.to_string(), version: Some(7), frame_rate: Some("30".into()), name: "Service".into(),
            review: vec![], slides: vec![("1".into(), jpeg.len() as u64, jpeg.len() as u64, 4)],
        };
        let mut bytes = serde_json::to_vec(&manifest).unwrap();
        bytes.push(b'\n');
        bytes.extend(&jpeg);
        bytes.extend(&jpeg);
        bytes.extend(b"clip");
        let digest = format!("{:x}", Sha256::digest(&bytes));
        let get = |input: &[u8], target: Target<'_>, allowed| {
            receive(input, bytes.len() as u64, &digest, &target, &dir, &canva::Progress::default(), || allowed)
        };
        let mut corrupted = bytes.clone();
        *corrupted.last_mut().unwrap() ^= 1;
        assert!(!prepared(&format!("{id}/..")));
        assert!(get(&bytes, Target::Plan("other"), true).is_err());
        assert!(get(&bytes, Target::Link(&url, 8, FrameRate::Fps30), true).is_err());
        assert!(get(&bytes, Target::Link(&url, 7, FrameRate::Fps60), true).is_err());
        assert!(get(&bytes, Target::Plan(id), false).is_err());
        assert!(get(&bytes[..bytes.len()-1], Target::Plan(id), true).is_err());
        assert!(get(&corrupted, Target::Plan(id), true).is_err());
        assert_eq!(fs::read_dir(&dir).unwrap().count(), 0);
        for target in [Target::Plan(id), Target::Link(&url, 7, FrameRate::Fps30)] {
            let from_plan = matches!(target, Target::Plan(_));
            let doc = get(&bytes, target, true).unwrap().doc;
            assert_eq!(doc.id == id, from_plan);
            let saved = folder(&dir, &doc).unwrap();
            assert_eq!(canva_sync::saved_version(saved, &doc.id), Some(7));
            let Element::Video { path, .. } = &doc.groups[0].slides[0].elements[1] else { panic!("missing clip") };
            assert_eq!(Path::new(path), saved.join("001.mov"));
            assert_eq!(fs::read(path).unwrap(), b"clip");
        }
        fs::remove_dir_all(dir).unwrap();
    }
}
