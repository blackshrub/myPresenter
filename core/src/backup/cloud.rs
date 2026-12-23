use super::*;
use bundle::{Manifest, Package, hash};

pub struct Cloud {
    client: ureq::Agent,
    url: String,
    booth: String,
    auth: String,
    machine: String,
}

impl Cloud {
    pub fn new(base: &Path, machine: &str) -> Result<Self> {
        // A new PC only needs the recovery code. Never send an existing
        // unconfigured booth's agent credentials to a default endpoint.
        let value = match std::env::var("MP_ACCESS_GATEWAY") {
            Ok(value) => value,
            Err(_)
                if base.join("sync/linked").exists()
                    || read_json(&base.join("settings.json"))
                        .is_ok_and(|s| s["first_run"] == true) =>
            {
                "https://presenter.gkbj.org".into()
            }
            Err(_) => return Err("unconfigured".into()),
        };
        let mut url = crate::remote::gateway_url(&value).ok_or("Invalid gateway")?;
        url.set_scheme(if url.scheme() == "wss" {
            "https"
        } else {
            "http"
        })
        .map_err(|_| "Invalid URL")?;
        url.set_path("/agent/backup/");
        crate::help::claude::tls();
        let client = ureq::Agent::config_builder()
            .timeout_connect(Some(Duration::from_secs(8)))
            // Budgets apply per request. Allow a slow 4 MiB block without
            // placing an overall time limit on a multi-day upload.
            .timeout_recv_response(Some(Duration::from_secs(120)))
            .timeout_global(Some(Duration::from_secs(600)))
            .max_redirects(0)
            .build()
            .into();
        let profile = read_json(&base.join("settings.access.json"))?;
        Ok(Self {
            client,
            url: url.into(),
            booth: profile["access_id"].as_str().ok_or("No booth")?.into(),
            auth: format!("Bearer {}", profile["token"].as_str().ok_or("No token")?),
            machine: machine.to_owned(),
        })
    }

    fn post(&self, path: &str, rev: &str, body: &[u8]) -> Result<Value> {
        let mut req = self
            .client
            .post(format!("{}{path}", self.url))
            .header("Authorization", &self.auth)
            .header("X-Booth", &self.booth)
            .header("X-Machine", &self.machine)
            .header("If-Match", rev);
        if path == "status"
            && let Ok(v) = std::env::var("MP_ACCESS_ENROLLMENT")
        {
            req = req.header("X-Booth-Enrollment", v);
        }
        let data = req
            .send(body)?
            .body_mut()
            .with_config()
            .limit(64 * 1024 * 1024)
            .read_to_vec()?;
        Ok(serde_json::from_slice(&data)?)
    }

    pub fn status(&self, job: &mut Job) -> Result<Value> {
        let adopt = job.dir.join("adopt");
        let status = job.network(|| match self.post("status", "", &[]) {
            Err(e)
                if adopt.exists()
                    && matches!(
                        e.downcast_ref::<ureq::Error>(),
                        Some(ureq::Error::StatusCode(403))
                    ) =>
            {
                self.client
                    .post(format!("{}adopt", self.url))
                    .header("X-Booth", &self.booth)
                    .header("X-Machine", &self.machine)
                    .header("X-New-Agent", self.auth.trim_start_matches("Bearer "))
                    .header("X-Handoff", fs::read_to_string(&adopt)?)
                    .send_empty()?;
                self.post("status", "", &[])
            }
            result => result,
        })?;
        flag(&adopt, false);
        atomic(
            &job.dir.join("handoff"),
            status["handoff"]
                .as_str()
                .ok_or("Missing ticket")?
                .as_bytes(),
        )?;
        atomic(
            &job.dir.join("code"),
            status["code"]
                .as_str()
                .ok_or("No recovery code")?
                .as_bytes(),
        )?;
        let sets = &status["sets"];
        job.report.saved = sets["event"]["saved"].as_u64().unwrap_or_default();
        job.report.data_saved = sets["data"]["saved"].as_u64().unwrap_or_default();
        job.report.expires = sets["move"]["expires"].as_u64().unwrap_or_default();
        Ok(status)
    }

    pub fn upload(&self, pack: &Package, job: &mut Job, status: &Value) -> Result<()> {
        let raw = serde_json::to_vec(&pack.manifest)?;
        let slot = &pack.manifest.mode;
        let revision = hash(&raw);
        if status["sets"][slot]["revision"] == revision {
            return Ok(());
        }
        let result = job.network(|| self.post(&format!("{slot}/stage"), "", &raw))?;
        if result["revision"] != revision {
            return Err("Incorrect manifest".into());
        }
        let missing = result["missing"].as_array().ok_or("Missing part list")?;
        let mut todo = vec![];
        let mut size = 0;
        for item in missing {
            let key = item.as_str().ok_or("Missing key")?;
            size += pack.index.get(key).ok_or("Unknown block")?.2 as u64;
            todo.push(key);
        }
        let total = pack.index.values().map(|v| v.2 as u64).sum::<u64>();
        job.start("uploading", total);
        job.confirm(total.checked_sub(size).ok_or("Invalid missing size")?, 0)?;
        for key in todo {
            job.check()?;
            let data = bundle::block(&pack.index, key)?;
            let original = data.len();
            let packed = if slot != "data" && result["packing"] == 1 {
                packing::pack(&data)
            } else {
                None
            };
            let digest = packed.as_deref().map(hash);
            let bytes = packed.as_deref().unwrap_or(&data);
            let url = format!("{}{slot}/{key}", self.url);
            let mut uncertain = false;
            let sent = job.network(|| {
                // A disconnect can lose the acknowledgement after a durable
                // write. Probe just that block before retransmitting its body.
                if uncertain && result["packing"] == 1 {
                    let ack = self
                        .client
                        .head(&url)
                        .header("Authorization", &self.auth)
                        .header("X-Booth", &self.booth)
                        .header("X-Machine", &self.machine)
                        .header("If-Match", &revision)
                        .call()?;
                    if ack.status().as_u16() == 204 {
                        return Ok(bytes.len());
                    }
                }
                uncertain = true;
                let mut req = self
                    .client
                    .put(&url)
                    .header("Authorization", &self.auth)
                    .header("X-Booth", &self.booth)
                    .header("X-Machine", &self.machine)
                    .header("If-Match", &revision)
                    .header("Content-Length", bytes.len().to_string());
                if let Some(digest) = &digest {
                    req = req.header("X-MP-Packed", digest);
                }
                let mut body = Paced {
                    data: std::io::Cursor::new(bytes),
                    start: Instant::now(),
                    dir: &job.dir,
                    mode: slot,
                };
                let mut response = req.send(ureq::SendBody::from_reader(&mut body))?;
                let raw = response
                    .body_mut()
                    .with_config()
                    .limit(1024)
                    .read_to_vec()?;
                if serde_json::from_slice::<Value>(&raw)?["ok"] != true {
                    return Err("Upload not confirmed".into());
                }
                Ok(bytes.len())
            })?;
            job.confirm(original as u64, sent)?;
        }
        job.check()?;
        job.phase("verifying");
        let receipt = job.network(|| self.post(&format!("{slot}/commit"), &revision, &[]))?;
        let saved = receipt["saved"].as_u64().ok_or("Missing confirmation")?;
        match slot.as_str() {
            "move" => job.report.expires = receipt["expires"].as_u64().ok_or("Missing expiry")?,
            "event" => job.report.saved = saved,
            _ => job.report.data_saved = saved,
        }
        Ok(())
    }

    pub fn restore(&self, base: &Path, job: &mut Job, slot: &str, code: &str) -> Result<()> {
        let auth = format!("Recovery {}", code.trim().replace([' ', '-'], ""));
        let url = format!("{}{slot}", self.url);
        let (manifest, rev, expires) = job.network(|| {
            let mut response = self
                .client
                .get(&url)
                .header("Authorization", &auth)
                .call()?;
            let expires = response
                .headers()
                .get("X-MP-Expires")
                .and_then(|v| v.to_str().ok()?.parse().ok())
                .unwrap_or_default();
            let raw = response
                .body_mut()
                .with_config()
                .limit(64 * 1024 * 1024)
                .read_to_vec()?;
            let manifest: Manifest = serde_json::from_slice(&raw)?;
            manifest.validate(slot)?;
            Ok((manifest, hash(&raw), expires))
        })?;
        job.report.expires = expires;
        job.report.rundown = manifest.label.clone();
        manifest.unpack(base, job, |key, len, job| {
            job.network(|| {
                let mut response = self
                    .client
                    .get(format!("{url}/{key}"))
                    .header("Authorization", &auth)
                    .header("If-Match", &rev)
                    .header("X-MP-Packing", "1")
                    .call()?;
                let digest = response.headers().get("X-MP-Packed").cloned();
                let body = response
                    .body_mut()
                    .with_config()
                    .limit(bundle::BLOCK as u64)
                    .read_to_vec()?;
                let wire = body.len();
                let corrupt =
                    || std::io::Error::new(std::io::ErrorKind::InvalidData, "Corrupt block");
                let data = if let Some(digest) = digest {
                    if digest.as_bytes() != hash(&body).as_bytes() {
                        return Err(corrupt().into());
                    }
                    packing::unpack(&body, len).ok_or_else(corrupt)?
                } else {
                    body
                };
                if data.len() != len || hash(&data) != key {
                    return Err(corrupt().into());
                }
                Ok((data, wire))
            })
        })?;
        job.check()?;
        let profile = read_json(&job.dir.join("incoming/settings.access.json"))?;
        if std::env::var_os("MP_ACCESS_GATEWAY").is_none() {
            atomic(&job.dir.join("incoming/linked"), b"presenter.gkbj.org")?;
        }
        let staged = Self::new(&job.dir.join("incoming"), &self.machine)?;
        let mut uncertain = false;
        job.network(|| {
            // A claim rotates the recovery code. If its response was lost,
            // check the new machine before trying to consume the code again.
            if uncertain {
                match staged.post("status", "", &[]) {
                    Ok(_) => return Ok(()),
                    Err(e)
                        if matches!(
                            e.downcast_ref::<ureq::Error>(),
                            Some(ureq::Error::StatusCode(403))
                        ) => {}
                    Err(e) => return Err(e),
                }
            }
            uncertain = true;
            self.client
                .post(format!("{url}/claim"))
                .header("Authorization", &auth)
                .header("If-Match", &rev)
                .header("X-Machine", &self.machine)
                .header(
                    "X-New-Agent",
                    profile["token"].as_str().ok_or("Missing key")?,
                )
                .send_empty()?;
            Ok(())
        })?;
        Ok(())
    }
}

// Bound the actual writes, not just the delay between multi-megabyte requests.
struct Paced<'a> {
    data: std::io::Cursor<&'a [u8]>,
    start: Instant,
    dir: &'a Path,
    mode: &'a str,
}

impl Read for Paced<'_> {
    fn read(&mut self, out: &mut [u8]) -> std::io::Result<usize> {
        if self.dir.join("cancel").exists()
            || self.dir.join("paused").exists()
            || self.mode != "data"
                && (self.dir.join("live").exists() || self.dir.join("broadcast").exists())
        {
            return Err(std::io::Error::other("Transfer paused"));
        }
        // A planned full move can use the idle link. Routine media and
        // text retain their limits, and Live still suspends all media.
        if self.mode == "move" {
            return self.data.read(out);
        }
        let speed = if self.mode == "event" {
            2_000_000.
        } else if self.dir.join("live").exists() || self.dir.join("broadcast").exists() {
            64_000.
        } else {
            500_000.
        };
        let target = Duration::from_secs_f64(self.data.position() as f64 / speed);
        std::thread::sleep(target.saturating_sub(self.start.elapsed()));
        let n = out.len().min(32768);
        self.data.read(&mut out[..n])
    }
}
