//! The paired gateway resolves public Drive links and scans downloads.
//! Never connect to a URL from the user or send Google credentials to a booth.
use super::{DeckUpdates, Imported, Phase, import_named};
use api::pb;
use sha2::{Digest, Sha256};
use std::{
    fs,
    io::{Read, Write},
    path::Path,
    time::Duration,
};
use url::Url;

const INVALID: &str = "Drive: link";
const UNAVAILABLE: &str = "Drive: unavailable";
const FILE: &str = "Drive: file";

pub(crate) fn valid(request: &pb::ImportDeck) -> bool {
    valid_url(&request.drive_url)
        && request
            == &pb::ImportDeck {
                library: "PPT".into(),
                drive_url: request.drive_url.clone(),
                ..Default::default()
            }
}

pub(crate) fn valid_media(m: &pb::ImportMedia) -> bool {
    if !m.path.is_empty() || m.music {
        return false;
    }
    if !m.upload.is_empty() {
        // The gateway's name for one staged file, never a path.
        return m
            == &pb::ImportMedia {
                upload: m.upload.clone(),
                background: m.background,
                ..Default::default()
            }
            && m.upload.len() == 32
            && m.upload.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'));
    }
    if !m.canva_url.is_empty() {
        return m
            == &pb::ImportMedia {
                canva_url: m.canva_url.clone(),
                ..Default::default()
            }
            && super::canva::parse(&m.canva_url).is_ok();
    }
    if !m.canva_package.is_empty() {
        return m.drive_url.is_empty()
            && m.drive_kind.is_empty()
            && !m.background
            && (1..=150).contains(&m.canva_page)
            && super::canva_package::prepared(&m.canva_package);
    }
    m.canva_page == 0
        && !m.canva_video
        && matches!(m.drive_kind.as_str(), "media" | "image" | "video")
        && valid_url(&m.drive_url)
}

pub(super) fn preview(
    link: &str,
    access: Option<&crate::remote::Access>,
    progress: &DeckUpdates,
) -> Result<pb::CanvaMediaPreview, String> {
    use std::time::Instant;
    let access = access.ok_or(UNAVAILABLE)?;
    let (mut endpoint, token) = access.agent_endpoint("canva-preview").ok_or(UNAVAILABLE)?;
    let url = super::canva::parse(link)?;
    let agent = super::import_agent();
    progress.report(Phase::CanvaLink, "", 0, 0);
    let start = Instant::now();
    let mut waiting = false;
    loop {
        if start.elapsed().as_secs() >= 277
            || !access
                .agent_endpoint("canva-preview")
                .is_some_and(|(_, t)| t == token)
        {
            return Err(UNAVAILABLE.into());
        }
        let auth = format!("Bearer {token}");
        let reply = if waiting {
            agent
                .get(endpoint.as_str())
                .config()
                .timeout_global(Some(Duration::from_secs(14)))
                .http_status_as_error(false)
                .build()
                .header("Authorization", &auth)
                .call()
        } else {
            agent
                .post(endpoint.as_str())
                .config()
                .timeout_global(Some(Duration::from_secs(14)))
                .http_status_as_error(false)
                .build()
                .header("Authorization", &auth)
                .header("Content-Type", "application/json")
                .send(
                    serde_json::json!({"url":url.as_str()})
                        .to_string()
                        .as_bytes(),
                )
        }
        .map_err(|_| UNAVAILABLE)?;
        match reply.status().as_u16() {
            200 => (),
            409 | 429 => return Err("Drive: busy".into()),
            503 => return Err("Canva: setup".into()),
            _ => return Err("Canva: link".into()),
        }
        let data: serde_json::Value =
            serde_json::from_reader(reply.into_body().into_reader().take(4 << 20))
                .map_err(|_| FILE)?;
        if let Some(ticket) = data["pending"].as_str() {
            if !waiting {
                if !(10..=80).contains(&ticket.len())
                    || !ticket
                        .bytes()
                        .all(|c| c.is_ascii_alphanumeric() || matches!(c, b'-' | b'_'))
                {
                    return Err(FILE.into());
                }
                endpoint.path_segments_mut().map_err(|_| FILE)?.push(ticket);
                waiting = true;
            }
            let count = |k: &str| data[k].as_u64().unwrap_or_default().min(150) as u32;
            progress.report(
                if count("total") > 0 {
                    Phase::CanvaSlides
                } else {
                    Phase::CanvaOpening
                },
                "",
                count("completed"),
                count("total"),
            );
            std::thread::sleep(Duration::from_millis(850));
            continue;
        }
        if data.get("error").is_some() {
            return Err("Canva: link".into());
        }
        let result: pb::CanvaMediaPreview = serde_json::from_value(data).map_err(|_| FILE)?;
        if !super::canva_package::prepared(&result.id) || !(1..=150).contains(&result.pages.len()) {
            return Err(FILE.into());
        }
        return Ok(result);
    }
}

fn valid_url(raw: &str) -> bool {
    if raw.len() > 2048 || raw.contains('\\') || raw.chars().any(char::is_whitespace) {
        return false;
    }
    let Ok(url) = Url::parse(raw) else {
        return false;
    };
    url.scheme() == "https"
        && url.username().is_empty()
        && url.password().is_none()
        && url.port().is_none()
        && matches!(url.host_str(), Some("drive.google.com" | "docs.google.com"))
}

fn receive(
    mut body: impl Read,
    path: &Path,
    size: u32,
    digest: &str,
    progress: &DeckUpdates,
    permitted: impl Fn() -> bool,
) -> Result<(), &'static str> {
    if !(1..=512 * 1024 * 1024).contains(&size) || digest.len() != 64 {
        return Err(FILE);
    }
    let mut file = fs::File::create_new(path).map_err(|_| FILE)?;
    let mut hash = Sha256::new();
    let mut buffer = [0u8; 64 * 1024];
    let mut count = 0;
    let mut last = 0;
    while count < size {
        let n = body.read(&mut buffer).map_err(|_| UNAVAILABLE)?;
        if n == 0 || n as u32 > size - count || !permitted() {
            return Err(UNAVAILABLE);
        }
        file.write_all(&buffer[..n]).map_err(|_| FILE)?;
        hash.update(&buffer[..n]);
        count += n as u32;
        let percent = (100 * count as u64) / size as u64;
        if percent != last {
            progress.report(Phase::DriveReceive, "", count, size);
            last = percent;
        }
    }
    if format!("{:x}", hash.finalize()) != digest {
        return Err(FILE);
    }
    Ok(())
}

pub(super) fn prepare(
    request: &pb::ImportDeck,
    access: Option<&crate::remote::Access>,
    system_fonts: bool,
    dir: &Path,
    progress: &DeckUpdates,
) -> Result<Imported, String> {
    if !valid(request) {
        return Err(INVALID.into());
    }
    download(
        "drive",
        serde_json::json!({"link":request.drive_url,"kind":"deck"}),
        "deck",
        access,
        dir,
        progress,
        |path, name, id, _| {
            import_named(
                path,
                "PPT",
                system_fonts,
                dir,
                Some((name, id)),
                None,
                progress,
            )
        },
    )
}

pub fn import_remote_media(
    request: &pb::ImportMedia,
    access: Option<&crate::remote::Access>,
    dir: &Path,
    progress: &DeckUpdates,
) -> Result<api::Answer, String> {
    if !valid_media(request) {
        return Err(INVALID.into());
    }
    if !request.canva_url.is_empty() {
        return preview(&request.canva_url, access, progress).map(api::Answer::CanvaMedia);
    }
    let (service, payload, kind) = if !request.upload.is_empty() {
        (
            "library-media",
            serde_json::json!({"upload":request.upload}),
            "media",
        )
    } else if request.canva_package.is_empty() {
        (
            "drive",
            serde_json::json!({"link":request.drive_url,"kind":request.drive_kind}),
            request.drive_kind.as_str(),
        )
    } else {
        (
            "canva-media",
            serde_json::json!({"package":request.canva_package,"page":request.canva_page,"video":request.canva_video}),
            if request.canva_video {
                "video"
            } else {
                "image"
            },
        )
    };
    // Stage outside the visible shelf. Only the verified, named copy is published.
    let staging = dir.parent().ok_or(FILE)?;
    let target = if request.background {
        dir.join("backgrounds")
    } else {
        dir.to_owned()
    };
    download(
        service,
        payload,
        kind,
        access,
        staging,
        progress,
        |path, name, _, origin| {
            progress.report(Phase::Saving, "", 0, 0);
            super::canva_media::copy(path, name, &target, origin)
        },
    )
    .map(|id| {
        api::Answer::Done(pb::Done {
            id,
            ..Default::default()
        })
    })
}

fn download<T>(
    service: &str,
    payload: serde_json::Value,
    kind: &str,
    access: Option<&crate::remote::Access>,
    dir: &Path,
    progress: &DeckUpdates,
    save: impl FnOnce(&Path, &str, &str, Option<&str>) -> Result<T, String>,
) -> Result<T, String> {
    let access = access.ok_or(UNAVAILABLE)?;
    let (endpoint, token) = access.agent_endpoint(service).ok_or(UNAVAILABLE)?;
    progress.report(
        match service {
            "drive" => Phase::DriveCheck,
            "library-media" => Phase::Downloading,
            _ => Phase::CanvaMedia,
        },
        "",
        0,
        0,
    );
    let reply = super::import_agent()
        .post(endpoint.as_str())
        .config()
        .timeout_connect(Some(Duration::from_secs(5)))
        .timeout_global(Some(Duration::from_secs(240)))
        .http_status_as_error(false)
        .build()
        .header("Authorization", &format!("Bearer {token}"))
        .header("Content-Type", "application/json")
        .send(payload.to_string().as_bytes())
        .map_err(|_| UNAVAILABLE)?;
    match reply.status().as_u16() {
        200 => {}
        400 => return Err(INVALID.into()),
        403 => return Err("Drive: access".into()),
        409 => return Err("Drive: changed".into()),
        413 | 415 | 422 => return Err(FILE.into()),
        429 => return Err("Drive: busy".into()),
        503 => return Err("Drive: setup".into()),
        _ => return Err(UNAVAILABLE.into()),
    }
    let header = |key: &str| {
        reply
            .headers()
            .get(key)
            .and_then(|s| s.to_str().ok())
            .ok_or(FILE)
    };
    let origin = if service == "canva-media" {
        header("X-Canva-Origin").ok().map(str::to_owned)
    } else {
        None
    };
    let size: u32 = header("Content-Length")?.parse().map_err(|_| FILE)?;
    let digest = header("X-Media-SHA256")?.to_owned();
    let name = url::form_urlencoded::parse(format!("n={}", header("X-Media-Name")?).as_bytes())
        .next()
        .ok_or(FILE)?
        .1
        .into_owned();
    if name.len() > 200 || name.contains(['/', '\\', ':']) || name.chars().any(char::is_control) {
        return Err(FILE.into());
    }
    let extension = Path::new(&name)
        .extension()
        .and_then(|e| e.to_str())
        .ok_or(FILE)?
        .to_ascii_lowercase();
    let limit = match (kind, extension.as_str()) {
        ("deck", "pdf" | "pptx") => 64,
        ("image" | "media", "png" | "jpg" | "jpeg" | "webp") => 24,
        ("video" | "media", "mp4") => 512,
        _ => return Err(FILE.into()),
    };
    if size > limit * 1024 * 1024 {
        return Err(FILE.into());
    }
    fs::create_dir_all(dir).map_err(|_| FILE)?;
    let id = format!("deck-{:016x}", super::unique(&name, size as usize));
    let path = dir.join(format!(".{id}.{extension}"));
    let result = receive(
        reply.into_body().into_reader(),
        &path,
        size,
        &digest,
        progress,
        || {
            access
                .agent_endpoint(service)
                .is_some_and(|(_, active)| active == token)
        },
    )
    .map_err(str::to_owned)
    .and_then(|()| save(&path, &name, &id, origin.as_deref()));
    let _ = fs::remove_file(&path);
    result
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_drive_links_without_paths_or_edits_can_reach_the_gateway() {
        let mut r = pb::ImportDeck {
            library: "PPT".into(),
            drive_url: "https://drive.google.com/file/d/abcdefghij/view".into(),
            ..Default::default()
        };
        assert!(valid(&r));
        r.path = "local.pdf".into();
        assert!(!valid(&r));
        r.path.clear();
        r.refresh_canva = true;
        assert!(!valid(&r));
        r.refresh_canva = false;
        for bad in [
            "https://drive.google.com.example.org/x",
            "https://a@docs.google.com/file",
            "file:///bad",
            "http://drive.google.com",
        ] {
            r.drive_url = bad.into();
            assert!(!valid(&r));
        }
    }

    #[test]
    fn drive_reader_verifies_size_digest_and_access() {
        let base = std::env::temp_dir().join(api::new_token());
        fs::create_dir(&base).unwrap();
        let data = b"%PDF-test";
        let hash = format!("{:x}", Sha256::digest(data));
        for (i, (size, digest, allowed)) in [
            (9, hash.as_str(), true),
            (8, &hash, true),
            (10, &hash, true),
            (9, &hash, false),
            (9, &"1".repeat(64), true),
        ]
        .into_iter()
        .enumerate()
        {
            let p = base.join(i.to_string());
            assert_eq!(
                receive(
                    data.as_slice(),
                    &p,
                    size,
                    digest,
                    &DeckUpdates::default(),
                    || allowed
                )
                .is_ok(),
                i == 0
            );
        }
        fs::remove_dir_all(base).unwrap();
    }
}
