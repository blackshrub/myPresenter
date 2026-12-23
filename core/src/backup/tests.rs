use super::*;
use engine::{model::*, store::Store};
use std::net::TcpListener;

#[test]
fn a_running_agent_refreshes_the_heartbeat_left_by_an_older_installation() {
    let pc = Pc::new();
    let dir = pc.0.join("sync");
    Job::new(&dir, "local", false).phase("complete");
    let path = dir.join("heartbeat");
    fs::write(&path, []).unwrap();
    for _ in 0..2 {
        fs::File::options()
            .write(true)
            .open(&path)
            .unwrap()
            .set_modified(SystemTime::now() - Duration::from_secs(60))
            .unwrap();
        assert_eq!(progress(&dir).unwrap().state, "stopped");
        heartbeat(&dir);
        assert_eq!(progress(&dir).unwrap().state, "complete");
    }
}

#[test]
fn cloud_packing_restores_original_bytes_and_enforces_block_bounds() {
    let jpeg = include_bytes!("../../../marketing/assets/mission-id.jpg");
    let packed = packing::pack(jpeg).unwrap();
    assert_eq!(packed[0], b'L');
    assert!(packed.len() < jpeg.len());
    assert_eq!(packing::unpack(&packed, jpeg.len()).unwrap(), jpeg);
    assert!(packing::unpack(&packed, bundle::BLOCK + 1).is_none());
    let sample = vec![7; 120_000];
    let packed = packing::pack(&sample).unwrap();
    assert_eq!(packed[0], b'B');
    assert_eq!(packing::unpack(&packed, sample.len()).unwrap(), sample);
    assert!(packing::unpack(&packed, sample.len() - 1).is_none());
    assert!(packing::unpack(&packed, sample.len() + 1).is_none());
    let mut random = vec![0; 128_000];
    getrandom::fill(&mut random).unwrap();
    assert!(packing::pack(&random).is_none());
}

#[test]
fn network_retries_only_temporary_failures_and_can_be_cancelled() {
    let pc = Pc::new();
    let job = pc.job("move");
    for code in [401, 403, 404, 409, 413, 507] {
        let mut n = 0;
        let _: Result<()> = job.network(|| {
            n += 1;
            assert_eq!(n, 1);
            Err(ureq::Error::StatusCode(code).into())
        });
    }
    let marker = job.dir.join("cancel");
    let wait = thread::spawn(move || {
        thread::sleep(Duration::from_millis(150));
        flag(&marker, true);
    });
    let result: Result<()> = job.network(|| Err(ureq::Error::StatusCode(503).into()));
    wait.join().unwrap();
    assert_eq!(result.unwrap_err().to_string(), "cancelled");
    assert_eq!(
        read_json(&job.dir.join("progress.json")).unwrap()["state"],
        "retrying"
    );
}

struct Pc(PathBuf);

impl Drop for Pc {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

impl Pc {
    fn new() -> Self {
        let path = std::env::temp_dir().join(format!("booth-{}", id()));
        fs::create_dir_all(path.join("sync")).unwrap();
        Settings::load_or_create(&path.join("settings.json")).unwrap();
        crate::remote::Access::load(path.join("settings.access.json")).unwrap();
        Self(path)
    }

    fn source() -> Self {
        let pc = Self::new();
        let base = &pc.0;
        let mut settings = Settings::default();
        settings.operator.language = "id".into();
        settings.audio.output = "default".into();
        settings.api.token = "old-api".into();
        settings.frame_rate = "30".into();
        settings.save(&base.join("settings.json")).unwrap();
        let media = base.join("imports/media");
        fs::create_dir_all(&media).unwrap();
        fs::write(media.join("current.jpg"), b"service").unwrap();
        fs::write(media.join("archive.mp4"), b"archive").unwrap();
        fs::write(media.join("unused.jpg"), b"unused").unwrap();
        let service = |name: &str, file: &str, date: &str, archived| Rundown {
            id: name.into(),
            name: name.into(),
            date: date.into(),
            archived,
            segments: vec![RundownSegment {
                id: "segment".into(),
                media: Some(SegmentMedia {
                    background_path: media.join(file).display().to_string(),
                    ..Default::default()
                }),
                ..Default::default()
            }],
            ..Default::default()
        };
        let lib = Library {
            presentations: vec![Presentation {
                id: "song".into(),
                name: "Lirik".into(),
                groups: vec![Group {
                    id: "g".into(),
                    name: "Verse".into(),
                    color: None,
                    slides: vec![Slide {
                        id: "s".into(),
                        notes: "Damai sejahtera".into(),
                        ..Default::default()
                    }],
                }],
                ..Default::default()
            }],
            rundowns: vec![
                service("Ibadah", "current.jpg", "2099-05-01", false),
                service("Liturgi", "archive.mp4", "2099-04-20", true),
            ],
            ..Default::default()
        };
        let mut db = SqliteStore::open(&base.join("library.db")).unwrap();
        db.import(&lib).unwrap();
        Publisher::new(base.join("sync")).publish(&db, true);
        pc
    }

    fn pack(&self, mode: &str) -> bundle::Package {
        bundle::Package::build(
            &self.0,
            mode,
            "",
            bundle::Format::Zstd,
            &mut Default::default(),
            || Ok(()),
        )
        .unwrap()
    }

    fn job(&self, mode: &str) -> Job {
        Job::new(&self.0.join("sync"), mode, false)
    }

    fn check(&self, full: bool) {
        let db = SqliteStore::open(&self.0.join("library.db")).unwrap();
        let lib = db.load().unwrap();
        assert_eq!(
            lib.presentations[0].groups[0].slides[0].notes,
            "Damai sejahtera"
        );
        assert_eq!(lib.rundowns.len(), 2);
        let path = &lib.rundowns.iter().find(|r| !r.archived).unwrap().segments[0]
            .media
            .as_ref()
            .unwrap()
            .background_path;
        assert_eq!(Path::new(path), self.0.join("imports/media/current.jpg"));
        assert_eq!(fs::read(path).unwrap(), b"service");
        assert_eq!(self.0.join("imports/media/archive.mp4").is_file(), full);
        assert_eq!(self.0.join("imports/media/unused.jpg").is_file(), full);
        let settings = Settings::load_or_create(&self.0.join("settings.json")).unwrap();
        assert!(settings.first_run && self.0.join("sync/review").exists());
        assert_eq!(settings.frame_rate, "30");
        assert_eq!(settings.operator.language, "id");
        #[cfg(target_os = "macos")]
        assert!(
            settings.device_config().is_none(),
            "require a local audio choice"
        );
        assert_ne!(settings.api.token, "old-api");
        crate::remote::Access::load(self.0.join("settings.access.json")).unwrap();
    }
}

#[test]
fn text_and_service_are_independent_and_only_the_selected_service_takes_media() {
    let pc = Pc::source();
    let text = pc.pack("data");
    assert_eq!(text.manifest.files.len(), 1);
    let pack = pc.pack("event");
    assert_eq!(pack.manifest.active, "Ibadah");
    assert_eq!(pack.manifest.files.len(), 2);
    assert!(pack.missing.is_empty());
    assert!(pack.index.contains_key(&bundle::hash(b"service")));
    let next = Pc::new();
    let job = &mut next.job("event");
    pack.manifest
        .unpack(&next.0, job, |key, len, _| {
            Ok((bundle::block(&pack.index, key)?, len))
        })
        .unwrap();
    flag(&job.dir.join("install"), true);
    assert!(install(&next.0).unwrap());
    next.check(false);
    assert!(!install(&next.0).unwrap());
    fs::remove_file(pc.0.join("imports/media/current.jpg")).unwrap();
    assert_eq!(pc.pack("event").missing.len(), 1);
    assert!(pc.pack("data").missing.is_empty());
    let mut lib = Library::default();
    for (date, name) in [
        ("2099-05-02", "later"),
        ("2099-05-01", "next"),
        ("", "unscheduled"),
    ] {
        lib.rundowns.push(Rundown {
            id: name.into(),
            date: date.into(),
            ..Default::default()
        });
    }
    assert_eq!(bundle::active(&lib, "", "2099-05-01").unwrap().id, "next");
    assert_eq!(
        bundle::active(&lib, "unscheduled", "2099-05-01")
            .unwrap()
            .id,
        "unscheduled"
    );
    assert!(bundle::active(&lib, "", "2100-01-01").is_none());
}

#[test]
fn a_windows_transfer_keeps_cues_and_only_remaps_media_that_arrived() {
    let pc = Pc::source();
    let original = r"D:\Ibadah\current.jpg";
    let missing = r"D:\Arsip\current.jpg";
    let mut db = SqliteStore::open(&pc.0.join("library.db")).unwrap();
    let mut library = db.load().unwrap();
    library.timers.push(Timer {
        id: "clock".into(),
        name: "Firman".into(),
        countdown_seconds: Some(600.),
        ..Default::default()
    });
    let segment = &mut library
        .rundowns
        .iter_mut()
        .find(|r| r.id == "Ibadah")
        .unwrap()
        .segments[0];
    segment.media.as_mut().unwrap().background_path = original.into();
    for (id, path) in [("opening", original), ("closing", missing)] {
        segment.after.push(Item {
            id: id.into(),
            kind: PlaylistItem::Media {
                name: id.into(),
                path: path.into(),
                standalone: true,
                playback: None,
                display_preset_id: None,
                display_override: None,
            },
            operator_note: original.into(), // A note is never a file reference.
            plan: PlanItemDetails {
                duration_seconds: Some(40),
                ..Default::default()
            },
        });
    }
    db.import(&library).unwrap();
    Publisher::new(pc.0.join("sync")).publish(&db, true);
    drop(db);
    let pack = pc.pack("local");
    // Model the original Windows filename in the manifest without requiring a D: drive.
    let mut mapped = serde_json::to_value(&pack.manifest).unwrap();
    for file in mapped["files"].as_array_mut().unwrap() {
        if file["target"] == "imports/media/current.jpg" {
            file["source"] = json!(original);
        }
    }
    let manifest: bundle::Manifest = serde_json::from_value(mapped).unwrap();
    let to = Pc::new();
    manifest
        .unpack(&to.0, &mut to.job("local"), |key, n, _| {
            Ok((bundle::block(&pack.index, key)?, n))
        })
        .unwrap();
    fs::write(to.0.join("sync/install"), []).unwrap();
    assert!(install(&to.0).unwrap());
    assert!(!install(&to.0).unwrap());
    to.check(true);
    let restored = SqliteStore::open(&to.0.join("library.db"))
        .unwrap()
        .load()
        .unwrap();
    assert_eq!(restored.timers[0].id, "clock");
    assert_eq!(restored.timers[0].countdown_seconds, Some(600.));
    let cards = &restored
        .rundowns
        .iter()
        .find(|r| r.id == "Ibadah")
        .unwrap()
        .segments[0]
        .after;
    assert_eq!(
        cards.iter().map(|c| &*c.id).collect::<Vec<_>>(),
        ["opening", "closing"]
    );
    assert_eq!(cards[0].operator_note, original);
    assert_eq!(cards[0].plan.duration_seconds, Some(40));
    assert!(
        matches!(&cards[0].kind, PlaylistItem::Media { path, .. } if Path::new(path) == to.0.join("imports/media/current.jpg"))
    );
    assert!(matches!(&cards[1].kind, PlaylistItem::Media { path, .. } if path == missing));
}

#[test]
fn a_legacy_disk_transfer_still_restores_and_cannot_mix_formats() {
    let pc = Pc::source();
    let mut pack = bundle::Package::build(
        &pc.0,
        "local",
        "",
        bundle::Format::Gzip,
        &mut Default::default(),
        || Ok(()),
    )
    .unwrap();
    let disk = Pc::new();
    let folder = disk.0.to_str().unwrap();
    transfer::write_folder(&pack, folder, &mut pc.job("local")).unwrap();
    let to = Pc::new();
    let cmd = json!({"receive":true,"value":folder});
    task(
        &to.0,
        "",
        &mut to.job("local"),
        &cmd,
        &mut Default::default(),
    )
    .unwrap();
    assert!(install(&to.0).unwrap());
    to.check(true);
    pack.manifest.version = 2;
    assert!(pack.manifest.validate("local").is_err());
    pack.manifest.version = 3;
    assert!(pack.manifest.validate("local").is_err());
}

#[test]
fn a_damaged_zstd_frame_with_a_matching_block_hash_never_installs() {
    let pc = Pc::source();
    let pack = pc.pack("data");
    let path = pc.0.join("sync/library.zst");
    let original = fs::read(&path).unwrap();
    let aborted = atomic_with(&path, |file| {
        file.write_all(b"partial")?;
        Err("interrupted".into())
    });
    assert!(aborted.is_err());
    assert_eq!(fs::read(&path).unwrap(), original);
    assert!(!path.with_file_name(".library.zst.partial").exists());
    let mut checksum = original.clone();
    *checksum.last_mut().unwrap() ^= 1;
    let mut window = original.clone();
    window[5] = 0x78; // 32 MiB window in a frame without a declared size.
    let mut extra = original.clone();
    extra.extend(zstd::encode_all(&[][..], 3).unwrap());
    let to = Pc::new();
    for bytes in [
        checksum,
        window,
        extra,
        original[..original.len() - 1].to_vec(),
    ] {
        let mut raw = serde_json::to_value(&pack.manifest).unwrap();
        assert_eq!(raw["version"], 2);
        assert_eq!(raw["files"][0]["target"], "library.zst");
        raw["files"][0]["size"] = json!(bytes.len());
        raw["files"][0]["parts"] = json!([bundle::hash(&bytes)]);
        let manifest: bundle::Manifest = serde_json::from_value(raw).unwrap();
        manifest.validate("data").unwrap();
        assert!(
            manifest
                .unpack(&to.0, &mut to.job("data"), |_, len, _| Ok((
                    bytes.clone(),
                    len
                )))
                .is_err()
        );
        assert!(!to.0.join("sync/incoming/library.db").exists());
        assert!(!install(&to.0).unwrap());
    }
}

#[test]
fn disk_verifies_blocks_resumes_and_never_replaces_an_existing_booth() {
    let pc = Pc::source();
    let file = pc.0.join("imports/media/current.jpg");
    let free = fs4::available_space(&pc.0).unwrap();
    assert!(free > 0);
    assert_eq!(
        bundle::check_space(
            &pc.0,
            u64::MAX,
            std::iter::once((file, 7)),
            &pc.job("local")
        )
        .unwrap_err()
        .to_string(),
        "diskFull"
    );
    flag(&pc.0.join("sync/broadcast"), true);
    assert!(pc.job("local").check().is_ok());
    assert!(pc.job("lan").check().is_ok());
    assert!(pc.job("move").check().is_err());
    let pack = pc.pack("local");
    let disk = Pc::new();
    let folder = disk.0.to_str().unwrap();
    let sender = &mut pc.job("local");
    atomic(&sender.dir.join("handoff"), "e".repeat(64).as_bytes()).unwrap();
    transfer::write_folder(&pack, folder, sender).unwrap();
    assert!(transfer::write_folder(&pack, folder, sender).is_err());
    let to = Pc::new();
    let job = &mut to.job("local");
    let bad = disk
        .0
        .join("myPresenter-transfer/blocks")
        .join(bundle::hash(b"unused"));
    fs::write(&bad, b"broken").unwrap();
    assert!(transfer::read_folder(folder, job).is_err());
    assert!(!install(&to.0).unwrap());
    fs::write(&bad, b"unused").unwrap();
    let cmd = json!({"receive":true,"value":folder});
    task(&to.0, "", job, &cmd, &mut Default::default()).unwrap();
    assert_eq!(job.report.state, "ready");
    assert!(install(&to.0).unwrap());
    assert!(to.0.join("sync/adopt").exists());
    to.check(true);
    assert!(task(&pc.0, "", sender, &cmd, &mut Default::default()).is_err());
    assert!(pc.0.join("imports/media/archive.mp4").exists());
}

#[test]
fn download_continues_after_process_restart_without_transferring_duplicates_twice() {
    let old = Pc::source();
    let new = Pc::new();
    let mut bytes = vec![1; bundle::BLOCK];
    bytes.extend_from_slice(b"tail");
    for name in ["duplicate.mp4", "other.mp4"] {
        fs::write(old.0.join("imports/media").join(name), &bytes).unwrap();
    }
    let pack = old.pack("move");
    let tail = bundle::hash(b"tail");
    let big = bundle::hash(&bytes[..bundle::BLOCK]);
    let first = pack
        .manifest
        .unpack(&new.0, &mut new.job("move"), |k, len, _| {
            if k == tail {
                return Err("interrupted".into());
            }
            Ok((bundle::block(&pack.index, k)?, len))
        });
    assert_eq!(first.unwrap_err().to_string(), "interrupted");
    assert!(!install(&new.0).unwrap());
    let mut job = new.job("move");
    let mut last = 0;
    pack.manifest
        .unpack(&new.0, &mut job, |k, len, _| {
            assert_ne!(k, big);
            if k == tail {
                last += 1;
            }
            Ok((bundle::block(&pack.index, k)?, len))
        })
        .unwrap();
    assert_eq!(last, 1);
    assert_eq!(job.report.done, job.report.total);
    assert!(job.transferred < bundle::BLOCK as u64);
    assert_eq!(
        fs::read(job.dir.join("incoming/imports/media/other.mp4")).unwrap(),
        bytes
    );
}

#[test]
fn lan_reconnects_mid_block_and_transfers_all_media_without_cloud() {
    let pc = Pc::source();
    let pack = pc.pack("lan");
    let mut job = pc.job("lan");
    let address = job.dir.join("pair");
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let source = listener.local_addr().unwrap();
    let proxy = TcpListener::bind("127.0.0.1:0").unwrap();
    let addr = proxy.local_addr().unwrap();
    let relay = thread::spawn(move || {
        use std::net::{Shutdown, TcpStream};
        for attempt in 0..2 {
            let (mut receiver, _) = proxy.accept().unwrap();
            let mut sender = TcpStream::connect(source).unwrap();
            let mut from = receiver.try_clone().unwrap();
            let mut to = sender.try_clone().unwrap();
            let requests = thread::spawn(move || {
                let _ = std::io::copy(&mut from, &mut to);
                let _ = to.shutdown(Shutdown::Write);
            });
            if attempt == 0 {
                // Relay the challenge, envelope and first authenticated block.
                // Close the connection in the middle of the next ciphertext.
                let mut challenge = [0; 32];
                sender.read_exact(&mut challenge).unwrap();
                receiver.write_all(&challenge).unwrap();
                for i in 0..3 {
                    let mut header = [0; 16];
                    sender.read_exact(&mut header).unwrap();
                    receiver.write_all(&header).unwrap();
                    let n = u32::from_be_bytes(header[12..].try_into().unwrap()) as usize;
                    let mut buf = vec![0; if i == 2 { n / 2 } else { n }];
                    sender.read_exact(&mut buf).unwrap();
                    receiver.write_all(&buf).unwrap();
                }
            } else {
                let _ = std::io::copy(&mut sender, &mut receiver);
            }
            let _ = receiver.shutdown(Shutdown::Both);
            let _ = sender.shutdown(Shutdown::Both);
            requests.join().unwrap();
        }
    });
    let sender = thread::spawn(move || transfer::serve_at(listener, &pack, &mut job).unwrap());
    for _ in 0..100 {
        if address.exists() {
            break;
        }
        thread::sleep(Duration::from_millis(10));
    }
    let invitation = fs::read_to_string(&address)
        .unwrap()
        .replace(&source.to_string(), &addr.to_string());
    let to = Pc::new();
    let job = &mut to.job("lan");
    let cmd = json!({"receive":true,"value":invitation});
    task(&to.0, "", job, &cmd, &mut Default::default()).unwrap();
    sender.join().unwrap();
    relay.join().unwrap();
    assert!(!address.exists());
    assert!(install(&to.0).unwrap());
    to.check(true);
}

#[test]
fn live_pauses_media_and_broadcast_probes_fail_closed() {
    let pc = Pc::new();
    let job = pc.job("move");
    assert!(job.check().is_ok());
    flag(&job.dir.join("live"), true);
    assert!(job.check().is_err());
    assert!(pc.job("data").check().is_ok());
    flag(&job.dir.join("live"), false);
    let upload = Job::new(&job.dir, "event", true);
    atomic(&job.dir.join("selected"), b"next").unwrap();
    assert_eq!(upload.check().unwrap_err().to_string(), "changed");
    flag(&job.dir.join("paused"), true);
    assert!(pc.job("data").check().is_err());
    assert!(vmix_busy("<vmix><streaming>True</streaming></vmix>"));
    assert!(vmix_busy("unavailable"));
    assert!(!vmix_busy(
        "<vmix><streaming>False</streaming><recording>False</recording></vmix>"
    ));
}

#[test]
#[ignore = "run against a temporary local Gateway"]
fn cloud_round_trip() {
    assert!(
        std::env::var("MP_ACCESS_GATEWAY")
            .unwrap()
            .starts_with("http://127.0.0.1:")
    );
    let pc = Pc::source();
    let machine = id();
    let job = &mut Job::new(&pc.0.join("sync"), "data", true);
    task(&pc.0, &machine, job, &Value::Null, &mut Default::default()).unwrap();
    assert!(job.report.data_saved > 0 && job.report.saved > 0);
    let code = fs::read_to_string(job.dir.join("code")).unwrap();
    let cloud = cloud::Cloud::new(&pc.0, &machine).unwrap();
    let mut move_job = pc.job("move");
    let previous = cloud.status(&mut move_job).unwrap();
    // Simulate an interrupted update to a large service. A later text-only
    // revision stays recoverable without replacing the last complete service.
    fs::remove_file(pc.0.join("imports/media/current.jpg")).unwrap();
    let mut settings = Settings::load_or_create(&pc.0.join("settings.json")).unwrap();
    settings.frame_rate = "60".into();
    settings.save(&pc.0.join("settings.json")).unwrap();
    assert!(
        task(
            &pc.0,
            &machine,
            &mut Job::new(&job.dir, "data", true),
            &Value::Null,
            &mut Default::default()
        )
        .is_err()
    );
    let status = cloud.status(&mut move_job).unwrap();
    assert_eq!(status["sets"]["event"], previous["sets"]["event"]);
    assert_ne!(
        status["sets"]["data"]["revision"],
        previous["sets"]["data"]["revision"]
    );
    fs::write(pc.0.join("imports/media/current.jpg"), b"service").unwrap();
    let jpeg = include_bytes!("../../../marketing/assets/mission-id.jpg");
    fs::write(pc.0.join("imports/media/unused.jpg"), jpeg).unwrap();
    let mut video = vec![0; bundle::BLOCK * 2 + 7];
    getrandom::fill(&mut video).unwrap();
    fs::write(pc.0.join("imports/media/archive.mp4"), &video).unwrap();
    settings.frame_rate = "30".into();
    settings.save(&pc.0.join("settings.json")).unwrap();
    let format = bundle::Format::for_gateway(&status);
    let pack = bundle::Package::build(
        &pc.0,
        "move",
        "",
        format,
        &mut Default::default(),
        || Ok(()),
    )
    .unwrap();
    cloud.upload(&pack, &mut move_job, &status).unwrap();
    assert!(move_job.report.expires > now());
    let to = Pc::new();
    let new_machine = id();
    let cmd = json!({"receive":true,"value":code});
    task(
        &to.0,
        &new_machine,
        &mut to.job("move"),
        &cmd,
        &mut Default::default(),
    )
    .unwrap();
    assert!(install(&to.0).unwrap());
    assert_eq!(
        fs::read(to.0.join("imports/media/unused.jpg")).unwrap(),
        jpeg
    );
    assert_eq!(
        fs::read(to.0.join("imports/media/archive.mp4")).unwrap(),
        video
    );
    to.check(true);
    let status = cloud::Cloud::new(&to.0, &new_machine)
        .unwrap()
        .status(&mut to.job("data"))
        .unwrap();
    assert_ne!(status["code"], code);
    assert!(status["sets"]["move"].is_null());
    assert!(cloud.status(job).is_err());
}

#[test]
fn the_tray_shows_the_app_icon() {
    // The tray asks for the icon by number. A wrong number shows the blank Windows icon.
    let id = include_str!("../../../ui/windows/runner/resource.h")
        .lines()
        .find_map(|l| l.strip_prefix("#define IDI_APP_ICON"))
        .unwrap()
        .trim();
    assert!(include_str!("tray.rs").contains(&format!("const APP_ICON: usize = {id};")));
}
