//! Most of a new full package is the same as the last one, and a ZIP keeps an unchanged file as the same
//! bytes. This source copies those bytes from the package of an earlier version, which Velopack keeps, and
//! fetches the rest with Range requests. The result is the published package, byte for byte, so its SHA-256
//! and signature are checked as after a full download. Any problem here ends in that full download.

use sha2::{Digest, Sha256};
use std::collections::HashMap;
use std::error::Error;
use std::fs::File;
use std::io::{Read, Seek, SeekFrom, Write};
use std::ops::Range;
use std::path::Path;
use std::sync::mpsc::Sender;
use std::time::{Duration, Instant};
use velopack::sources::{HttpSource, UpdateSource};
use velopack::{VelopackAsset, VelopackAssetFeed, bundle::Manifest, locator};

/// The list of files at the end of a package takes 35 to 70 KB. shortcut: a longer list than this means a
/// full download, raise it when a package has more than about 2,000 files.
const TAIL: u64 = 256 << 10;

pub(super) struct Reuse {
    pub full: HttpSource,
    pub url: String,
    pub timeout: Duration,
}

impl UpdateSource for Reuse {
    fn get_release_feed(&self, channel: &str, app: &Manifest, user: &str) -> Result<VelopackAssetFeed, velopack::Error> {
        self.full.get_release_feed(channel, app, user)
    }

    /// Velopack deletes the earlier package after this returns.
    fn download_release_entry(&self, asset: &VelopackAsset, file: &Path, progress: Option<Sender<i16>>) -> Result<(), velopack::Error> {
        if asset.Type == "Full"
            && let Some((old, _)) = file.parent().and_then(locator::find_latest_full_package)
        {
            match self.rebuild(&old, asset, file, progress.as_ref()) {
                Ok(fetched) => {
                    println!("update {}: fetched {:.1} of {:.1} MB", asset.Version, fetched as f64 / 1e6, asset.Size as f64 / 1e6);
                    return Ok(());
                }
                Err(e) => eprintln!("update {}: {e}, downloading the full package", asset.Version),
            }
        }
        self.full.download_release_entry(asset, file, progress)
    }
}

impl Reuse {
    /// Writes the package to `file` and returns how many bytes came from the server.
    fn rebuild(&self, old: &Path, asset: &VelopackAsset, file: &Path, progress: Option<&Sender<i16>>) -> Result<u64, Box<dyn Error>> {
        crate::help::claude::tls();
        let agent: ureq::Agent = ureq::Agent::config_builder()
            .timeout_connect(Some(Duration::from_secs(10)))
            .timeout_recv_response(Some(Duration::from_secs(15)))
            .build()
            .into();
        let url = format!("{}/{}", self.url.trim_end_matches('/'), asset.FileName);
        let (size, end) = (asset.Size, Instant::now() + self.timeout);
        let get = |part: &Range<u64>| -> Result<Box<dyn Read>, Box<dyn Error>> {
            let bytes = format!("{}-{}", part.start, part.end - 1);
            let reply = agent
                .get(&url)
                .config()
                .timeout_global(Some(end.saturating_duration_since(Instant::now())))
                .build()
                .header("Range", format!("bytes={bytes}"))
                .header("Accept-Encoding", "identity")
                .call()?;
            let range = reply.headers().get("Content-Range").and_then(|r| r.to_str().ok());
            if reply.status() != 206 || range != Some(&format!("bytes {bytes}/{size}")) {
                return Err("the server does not send parts of the package".into());
            }
            Ok(Box::new(reply.into_body().into_reader().take(part.end - part.start)))
        };

        let mut old = File::open(old)?;
        let old_size = old.metadata()?.len();
        let mut tail = Vec::new();
        old.seek(SeekFrom::Start(old_size.saturating_sub(TAIL)))?;
        old.read_to_end(&mut tail)?;
        let (files, _) = index(&tail, old_size).ok_or("the earlier package is not readable")?;
        let have: HashMap<_, _> = files.into_iter().map(|(at, record)| (record, at)).collect();

        tail.clear();
        get(&(size.saturating_sub(TAIL)..size))?.read_to_end(&mut tail)?;
        let (files, directory) = index(&tail, size).ok_or("the list of files is not readable")?;

        // The parts in order: bytes to fetch, or bytes to copy and where they are in the earlier package.
        let mut parts: Vec<(Range<u64>, Option<u64>)> = Vec::new();
        for (at, record) in files {
            let from = have.get(&record).filter(|had| had.end - had.start == at.end - at.start);
            match parts.last_mut() {
                Some((part, None)) if from.is_none() => part.end = at.end,
                _ => parts.push((at, from.map(|had| had.start))),
            }
        }
        let fetch = |(at, from): &(Range<u64>, Option<u64>)| if from.is_none() { at.end - at.start } else { 0 };
        let total = tail.len() as u64 + parts.iter().map(fetch).sum::<u64>();

        let mut out = File::create(file)?;
        let mut sum = Sha256::new();
        let (mut done, mut step) = (tail.len() as u64, 0);
        let mut buffer = vec![0; 1 << 20];
        for (at, from) in &parts {
            let mut input = match from {
                Some(start) => {
                    old.seek(SeekFrom::Start(*start))?;
                    Box::new((&old).take(at.end - at.start))
                }
                None => get(at)?,
            };
            loop {
                let n = input.read(&mut buffer)?;
                if n == 0 {
                    break;
                }
                out.write_all(&buffer[..n])?;
                sum.update(&buffer[..n]);
                if from.is_none() {
                    done += n as u64;
                    let now = (done * 20 / total) as i16 * 5; // steps of 5%, as in the full download
                    if now > step {
                        step = now;
                        progress.map(|p| p.send(now));
                    }
                }
            }
        }
        let list = &tail[tail.len() - (size - directory) as usize..];
        out.write_all(list)?;
        sum.update(list);
        if !format!("{:x}", sum.finalize()).eq_ignore_ascii_case(&asset.SHA256) {
            return Err("the package made from the earlier one is different".into());
        }
        Ok(total)
    }
}

type Files = Vec<(Range<u64>, Vec<u8>)>;

/// The files of a ZIP in order, read from its last bytes: where each one is, and its record without that
/// place. Equal records mean the same name, time, method, sizes and CRC-32. Also where the list starts.
fn index(tail: &[u8], size: u64) -> Option<(Files, u64)> {
    let int = |at: usize, len: usize| Some(tail.get(at..at + len)?.iter().rev().fold(0u64, |n, b| n << 8 | u64::from(*b)));
    let end = tail.windows(4).rposition(|w| w == b"PK\x05\x06")?;
    let (count, directory) = (int(end + 10, 2)?, int(end + 16, 4)?);
    let mut at = directory.checked_sub(size - tail.len() as u64)? as usize;
    let mut found = Vec::new();
    for _ in 0..count {
        let len = 46 + (int(at + 28, 2)? + int(at + 30, 2)? + int(at + 32, 2)?) as usize;
        let mut record = tail.get(at..at + len)?.to_vec();
        record[42..46].fill(0);
        found.push((int(at + 42, 4)?, record));
        at += len;
    }
    found.sort();
    // Each file ends where the next one starts, and together they fill the ZIP up to the list.
    let ends: Vec<u64> = found.iter().skip(1).map(|f| f.0).chain([directory]).collect();
    let whole = found.first()?.0 == 0 && found.last()?.0 <= directory && at <= end;
    whole.then(|| (found.into_iter().zip(ends).map(|((start, record), end)| (start..end, record)).collect(), directory))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{BufRead, BufReader};
    use std::sync::{Arc, Mutex};

    /// A ZIP with stored files, in the layout of a package.
    fn package(files: &[(&str, &[u8])]) -> Vec<u8> {
        let (mut zip, mut list) = (Vec::new(), Vec::new());
        for (name, data) in files {
            let mut crc = flate2::Crc::new();
            crc.update(data);
            let mut head = vec![20, 0, 0, 0, 0, 0, 0, 0, 33, 0]; // version 2.0, stored, 1 Jan 1980
            for n in [crc.sum(), data.len() as u32, data.len() as u32, name.len() as u32] {
                head.extend(n.to_le_bytes()); // the last one is two lengths of 16 bits: name and extra
            }
            list.extend([&b"PK\x01\x02\x14\x00"[..], &head, &[0; 10], &(zip.len() as u32).to_le_bytes(), name.as_bytes()].concat());
            zip.extend([&b"PK\x03\x04"[..], &head, name.as_bytes(), data].concat());
        }
        let (count, start) = ((files.len() as u16).to_le_bytes(), (zip.len() as u32).to_le_bytes());
        let size = (list.len() as u32).to_le_bytes();
        [&zip[..], &list, b"PK\x05\x06\0\0\0\0", &count, &count, &size, &start, &[0; 2]].concat()
    }

    /// Serves `package` and lists the Range of each request for it ("" for a request without one).
    fn serve(package: Vec<u8>, ranges: bool) -> (String, Arc<Mutex<Vec<String>>>) {
        let server = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = format!("http://{}/", server.local_addr().unwrap());
        let asked = Arc::new(Mutex::new(Vec::new()));
        let log = asked.clone();
        std::thread::spawn(move || {
            for stream in server.incoming() {
                let mut stream = stream.unwrap();
                let lines: Vec<String> =
                    BufReader::new(&stream).lines().map_while(Result::ok).take_while(|l| !l.is_empty()).collect();
                if !lines.first().is_some_and(|l| l.contains("/new-full.nupkg")) {
                    continue; // another program on this server looks at new ports
                }
                let range = lines.iter().find_map(|l| l.to_lowercase().strip_prefix("range: bytes=").map(String::from));
                log.lock().unwrap().push(range.clone().unwrap_or_default());
                let (status, body) = match range.filter(|_| ranges) {
                    Some(r) => {
                        let (from, to) = r.split_once('-').unwrap();
                        let body = &package[from.parse().unwrap()..=to.parse().unwrap()];
                        (format!("206 Partial Content\r\nContent-Range: bytes {r}/{}", package.len()), body)
                    }
                    None => ("200 OK".into(), &package[..]),
                };
                let head = format!("HTTP/1.1 {status}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n", body.len());
                let _ = stream.write_all(head.as_bytes()).and_then(|()| stream.write_all(body));
            }
        });
        (url, asked)
    }

    #[test]
    fn a_new_package_reuses_the_unchanged_files_of_the_earlier_one() {
        let noise = |seed: u32, len: u32| -> Vec<u8> { (0..len).map(|i| ((i ^ seed).wrapping_mul(2_654_435_761) >> 24) as u8).collect() };
        let (same, before, after, added) = (noise(1, 900_000), noise(2, 400_000), noise(3, 400_000), noise(4, 300_000));
        let about = |v: &str| format!("<package><metadata><id>app</id><version>{v}</version></metadata></package>").into_bytes();
        let (one, two) = (about("1.0.0"), about("1.0.1"));
        let old = package(&[("app.nuspec", &one), ("removed", &added), ("same", &same), ("changed", &before), ("last", &same)]);
        let new = package(&[("app.nuspec", &two), ("same", &same), ("changed", &after), ("added", &added), ("last", &same)]);
        // The same list of files as in `old`, but other bytes behind it.
        let mut damaged = old.clone();
        let at = damaged.windows(64).position(|w| w == &same[..64]).unwrap();
        damaged[at] ^= 1;

        let dir = std::env::temp_dir().join(format!("mp-update-reuse-{}", std::process::id()));
        for (case, earlier, ranges, whole) in [
            ("reuse", Some(&old), true, false),
            ("damaged", Some(&damaged), true, true),
            ("no Range", Some(&old), false, true),
            ("not a package", Some(&same), true, true),
            ("no earlier package", None, true, true),
        ] {
            let _ = std::fs::remove_dir_all(&dir);
            std::fs::create_dir_all(&dir).unwrap();
            if let Some(earlier) = earlier {
                std::fs::write(dir.join("app-1.0.0-full.nupkg"), earlier).unwrap();
            }
            let (url, asked) = serve(new.clone(), ranges);
            let source = Reuse { full: HttpSource::new(&url), url, timeout: Duration::from_secs(20) };
            let asset = VelopackAsset {
                Type: "Full".into(),
                FileName: "new-full.nupkg".into(),
                SHA256: format!("{:X}", Sha256::digest(&new)),
                Size: new.len() as u64,
                ..Default::default()
            };
            let (progress, steps) = std::sync::mpsc::channel();
            let file = dir.join("new-full.partial");
            source.download_release_entry(&asset, &file, Some(progress)).unwrap();
            assert!(std::fs::read(&file).unwrap() == new, "{case}: other bytes");
            assert_eq!(steps.iter().last(), Some(100), "{case}");
            let asked = asked.lock().unwrap();
            assert_eq!(asked.last().unwrap().is_empty(), whole, "{case}: {asked:?}");
            if case == "reuse" {
                // The list, the first file, then "changed" and "added" together.
                assert_eq!(asked.len(), 3, "{asked:?}");
                assert!(asked[1].starts_with("0-"), "{asked:?}");
            }
        }
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
