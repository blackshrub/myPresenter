//! Offline transfers. The public invitation contains the LAN endpoint and a random
//! pairing secret. Only a challenge response crosses the wire, never that secret.
use super::*;
use bundle::{Manifest, Package, block, hash};
use ring::{
    aead, hmac,
    rand::{SecureRandom, SystemRandom},
};
use std::net::{IpAddr, Ipv4Addr, SocketAddrV4, TcpListener, TcpStream};

fn envelope(pack: &Package, dir: &Path) -> Result<Vec<u8>> {
    let ticket = fs::read_to_string(dir.join("handoff")).unwrap_or_default();
    Ok(serde_json::to_vec(&(&pack.manifest, ticket))?)
}

fn receive(
    raw: &[u8],
    mode: &str,
    job: &mut Job,
    get: impl FnMut(&str, usize, &Job) -> Result<(Vec<u8>, usize)>,
) -> Result<()> {
    let (manifest, ticket): (Manifest, String) = serde_json::from_slice(raw)?;
    manifest.validate(mode)?;
    job.report.rundown = manifest.label.clone();
    let base = job.dir.parent().unwrap().to_owned();
    manifest.unpack(&base, job, get)?;
    if !ticket.is_empty() {
        if ticket.len() != 64 || !ticket.bytes().all(|c| c.is_ascii_hexdigit()) {
            return Err("Invalid transfer ticket".into());
        }
        atomic(&job.dir.join("incoming/adopt"), ticket.as_bytes())?;
    }
    Ok(())
}

fn disk(folder: &str) -> Result<PathBuf> {
    let path = Path::new(folder);
    if !path.is_absolute() || !path.is_dir() {
        return Err("folder".into());
    }
    if path
        .file_name()
        .is_some_and(|v| v == "myPresenter-transfer")
    {
        return Ok(path.into());
    }
    Ok(path.join("myPresenter-transfer"))
}

pub fn write_folder(pack: &Package, folder: &str, job: &mut Job) -> Result<()> {
    let root = disk(folder)?;
    let dest = root.parent().ok_or("folder")?.canonicalize()?;
    if dest.starts_with(job.dir.parent().ok_or("folder")?.canonicalize()?) || root.is_symlink() {
        return Err("folder".into());
    }
    if root.join("manifest.json").exists() {
        return Err("occupied".into());
    }
    fs::create_dir_all(root.join("blocks"))?;
    let total = pack.index.values().map(|v| v.2 as u64).sum();
    bundle::check_space(
        &root,
        total,
        pack.index
            .iter()
            .map(|(key, v)| (root.join("blocks").join(key), v.2 as u64)),
        job,
    )?;
    job.start("copying", total);
    for (key, (_, _, len)) in &pack.index {
        job.check()?;
        let file = root.join("blocks").join(key);
        let missing = !file.is_file() || hash(&fs::read(&file)?) != *key;
        if missing {
            atomic(&file, &block(&pack.index, key)?)?;
            if hash(&fs::read(&file)?) != *key {
                return Err("Verification failed".into());
            }
        }
        job.confirm(*len as u64, if missing { *len } else { 0 })?;
    }
    atomic(&root.join("manifest.json"), &envelope(pack, &job.dir)?)
}

pub fn read_folder(folder: &str, job: &mut Job) -> Result<()> {
    let root = disk(folder)?;
    let manifest = root.join("manifest.json");
    if !manifest.is_file() || fs::metadata(&manifest)?.len() > 64 * 1024 * 1024 {
        return Err("folder".into());
    }
    receive(&fs::read(manifest)?, "local", job, |k, len, _| {
        let mut buf = vec![];
        fs::File::open(root.join("blocks").join(k))?
            .take(bundle::BLOCK as u64 + 1)
            .read_to_end(&mut buf)?;
        Ok((buf, len))
    })
}

fn setup(stream: &TcpStream) -> Result<()> {
    stream.set_read_timeout(Some(Duration::from_secs(15)))?;
    stream.set_write_timeout(Some(Duration::from_secs(30)))?;
    stream.set_nodelay(true)?;
    Ok(())
}

fn key(secret: &str) -> aead::LessSafeKey {
    let bytes = Sha256::digest(secret);
    aead::LessSafeKey::new(aead::UnboundKey::new(&aead::AES_256_GCM, &bytes).expect("256 bits"))
}

fn send(
    stream: &mut TcpStream,
    key: &aead::LessSafeKey,
    mut bytes: Vec<u8>,
    aad: &str,
) -> Result<()> {
    let mut nonce = [0; 12];
    SystemRandom::new()
        .fill(&mut nonce)
        .map_err(|_| "Random source unavailable")?;
    key.seal_in_place_append_tag(
        aead::Nonce::assume_unique_for_key(nonce),
        aead::Aad::from(aad.as_bytes()),
        &mut bytes,
    )
    .map_err(|_| "Encryption failed")?;
    stream.write_all(&nonce)?;
    stream.write_all(&(bytes.len() as u32).to_be_bytes())?;
    stream.write_all(&bytes)?;
    Ok(())
}

fn recv(stream: &mut TcpStream, key: &aead::LessSafeKey, aad: &str, max: usize) -> Result<Vec<u8>> {
    let mut nonce = [0; 12];
    let mut len = [0; 4];
    stream.read_exact(&mut nonce)?;
    stream.read_exact(&mut len)?;
    let n = u32::from_be_bytes(len) as usize;
    if n > max + 16 {
        return Err("Transfer too large".into());
    }
    let mut buf = vec![0; n];
    stream.read_exact(&mut buf)?;
    let n = key
        .open_in_place(
            aead::Nonce::assume_unique_for_key(nonce),
            aead::Aad::from(aad.as_bytes()),
            &mut buf,
        )
        .map_err(|_| "Wrong pairing code")?
        .len();
    buf.truncate(n);
    Ok(buf)
}

pub fn serve(pack: &Package, job: &mut Job) -> Result<()> {
    let addr = if_addrs::get_if_addrs()?
        .into_iter()
        .filter(|i| i.is_oper_up())
        .find_map(|i| match i.ip() {
            IpAddr::V4(ip) if ip.is_private() || ip.is_link_local() => Some(ip),
            _ => None,
        })
        .ok_or("network")?;
    let listener = TcpListener::bind((addr, 0))?;
    serve_at(listener, pack, job)
}

pub(super) fn serve_at(listener: TcpListener, pack: &Package, job: &mut Job) -> Result<()> {
    listener.set_nonblocking(true)?;
    let secret = api::new_token();
    let invitation = format!("{} {}", listener.local_addr()?, secret);
    atomic(&job.dir.join("pair"), invitation.as_bytes())?;
    let outcome = (|| {
        let mut since = Instant::now();
        let raw = envelope(pack, &job.dir)?;
        let mut confirmed = std::collections::BTreeSet::new();
        job.phase("pairing");
        while since.elapsed() < Duration::from_secs(900) {
            job.check()?;
            let (mut socket, peer) = match listener.accept() {
                Ok(c) => c,
                Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                    std::thread::sleep(Duration::from_millis(200));
                    continue;
                }
                Err(e) => return Err(e.into()),
            };
            if !matches!(peer.ip(),IpAddr::V4(ip) if allowed(ip)) {
                continue;
            }
            // Darwin inherits O_NONBLOCK from the listener. Only accept() is
            // polled. The authenticated stream uses blocking reads with timeouts.
            socket.set_nonblocking(false)?;
            setup(&socket)?;
            let mut challenge = [0; 32];
            SystemRandom::new()
                .fill(&mut challenge)
                .map_err(|_| "Random source unavailable")?;
            let mac = hmac::Key::new(hmac::HMAC_SHA256, secret.as_bytes());
            let mut proof = [0; 32];
            if socket.write_all(&challenge).is_err()
                || socket.read_exact(&mut proof).is_err()
                || hmac::verify(&mac, &challenge, &proof).is_err()
            {
                continue;
            }
            let session = key(&secret);
            if job.report.state == "pairing" {
                job.start("sending", pack.index.values().map(|v| v.2 as u64).sum());
            } else {
                job.phase("sending");
            }
            // After an authenticated disconnect allow the same invitation to
            // reconnect. Never change the manifest in the middle of a session.
            let mut pending = None;
            let sent = send(&mut socket, &session, raw.clone(), &hash(&challenge));
            // A receiver can spend minutes rechecking a large partial copy.
            // Keep cancellation responsive while no block has been requested.
            socket.set_read_timeout(Some(Duration::from_secs(1)))?;
            while sent.is_ok() {
                job.check()?;
                match socket.peek(&mut [0u8]) {
                    Err(e)
                        if matches!(
                            e.kind(),
                            std::io::ErrorKind::TimedOut | std::io::ErrorKind::WouldBlock
                        ) =>
                    {
                        continue;
                    }
                    Err(_) | Ok(0) => break,
                    Ok(_) => {}
                }
                let Ok(bytes) = recv(&mut socket, &session, "request", 64) else {
                    break;
                };
                let request = String::from_utf8(bytes)?;
                // The next authenticated request acknowledges the preceding block.
                if let Some((key, len)) = pending.take()
                    && confirmed.insert(key)
                {
                    job.advance(len)?;
                }
                if request == "done" {
                    job.confirm(job.report.total - job.report.done, 0)?;
                    return Ok(());
                }
                let data = block(&pack.index, &request)?;
                let len = data.len();
                if send(&mut socket, &session, data, &request).is_err() {
                    break;
                }
                pending = Some((request, len));
            }
            since = Instant::now();
            job.phase("retrying");
        }
        Err("expired".into())
    })();
    let _ = fs::remove_file(job.dir.join("pair"));
    outcome
}

fn allowed(ip: Ipv4Addr) -> bool {
    ip.is_private() || ip.is_link_local() || cfg!(test) && ip.is_loopback()
}

pub fn connect(invitation: &str, job: &mut Job) -> Result<()> {
    let (addr, secret) = invitation.trim().split_once(' ').ok_or("pair")?;
    let addr: SocketAddrV4 = addr.parse().map_err(|_| "pair")?;
    if !allowed(*addr.ip()) {
        return Err("pair".into());
    }
    let secret = secret.trim().to_ascii_uppercase();
    let session = key(&secret);
    let dial = || -> Result<_> {
        let mut stream = TcpStream::connect_timeout(&addr.into(), Duration::from_secs(8))?;
        setup(&stream)?;
        let mut challenge = [0; 32];
        stream.read_exact(&mut challenge)?;
        let mac = hmac::Key::new(hmac::HMAC_SHA256, secret.as_bytes());
        stream.write_all(hmac::sign(&mac, &challenge).as_ref())?;
        let raw = recv(&mut stream, &session, &hash(&challenge), 64 * 1024 * 1024)?;
        Ok((stream, raw))
    };
    let (mut stream, raw) = dial().map_err(|_| "pair")?;
    receive(&raw, "lan", job, |k, len, job| {
        let mut reconnect = false;
        job.network(|| {
            if reconnect {
                let (next, manifest) = dial()?;
                if manifest != raw {
                    return Err("changed".into());
                }
                stream = next;
            }
            reconnect = true;
            send(&mut stream, &session, k.as_bytes().to_owned(), "request")?;
            Ok((recv(&mut stream, &session, k, bundle::BLOCK)?, len))
        })
    })?;
    let _ = send(&mut stream, &session, b"done".to_vec(), "request");
    Ok(())
}
