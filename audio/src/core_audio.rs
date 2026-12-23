//! Core Audio via CPAL. Enumerated devices use an AUHAL tied to one UID. Opening CPAL's
//! DefaultOutput directly would allow macOS to reroute it during a USB disconnect.
use crate::device::{Config, DeviceInfo, Feed, Stats, pin_device};
use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, mpsc::SyncSender};
use std::time::{Duration, Instant};

fn outputs() -> Result<(Vec<DeviceInfo>, Vec<cpal::Device>), String> {
    let host = cpal::default_host();
    let default = host.default_output_device().and_then(|d| d.id().ok());
    Ok(host
        .output_devices()
        .map_err(|e| e.to_string())?
        .filter_map(|device| {
            let uid = device.id().ok()?;
            let config = device.default_output_config().ok()?;
            let info = DeviceInfo {
                id: uid.to_string(),
                name: device.description().ok()?.name().to_owned(),
                channels: config.channels() as usize,
                rate: config.sample_rate(),
                default: default.as_ref() == Some(&uid),
            };
            Some((info, device))
        })
        .unzip())
}

pub fn devices() -> Result<Vec<DeviceInfo>, String> {
    outputs().map(|(info, _)| info)
}

pub fn run(
    feed: Feed,
    cfg: &Config,
    start: Instant,
    stats: &Stats,
    stop: &AtomicBool,
    ready: SyncSender<Result<(), String>>,
) {
    let feed = Arc::new(Mutex::new(feed));
    let mut uid = cfg.device.clone();
    let mut ready = Some(ready);
    let mut silence = [0.0; 960];
    while !stop.load(Ordering::Relaxed) {
        let stream = (|| -> Result<(), String> {
            let (list, devices) = outputs()?;
            let index = pin_device(&list, &mut uid)?;
            let info = &list[index];
            let device = &devices[index];
            let config = device
                .default_output_config()
                .map_err(|e| e.to_string())?
                .config();
            let channels = config.channels as usize;
            let rate = config.sample_rate;
            if !(32_000..=384_000).contains(&rate) || cfg.map.iter().any(|&ch| ch >= channels) {
                return Err(format!(
                    "{}: check the sample rate ({rate} Hz) and channels ({channels})",
                    info.name
                ));
            }
            feed.lock().expect("feed").set_rate(rate);
            let data = Arc::clone(&feed);
            let failed = Arc::new(AtomicBool::new(false));
            let lost = Arc::clone(&failed);
            let stream = device
                .build_output_stream(
                    config,
                    move |out: &mut [f32], info| {
                        let time = info.timestamp();
                        let latency = time.playback.duration_since(time.callback);
                        // Never wait for the device worker on Core Audio's real-time thread.
                        if let Ok(mut data) = data.try_lock() {
                            data.fill(out, channels, (start.elapsed() + latency).as_secs_f64());
                        } else {
                            out.fill(0.0);
                        }
                    },
                    move |_| lost.store(true, Ordering::Release),
                    None,
                )
                .map_err(|e| e.to_string())?;
            let mut written = stats.written.load(Ordering::Relaxed);
            let mut last = Instant::now();
            stream.play().map_err(|e| e.to_string())?;
            while !stop.load(Ordering::Relaxed) {
                std::thread::sleep(Duration::from_millis(30));
                if failed.load(Ordering::Acquire) || last.elapsed() > Duration::from_secs(1) {
                    return Err(format!("{}: Core Audio stopped", info.name));
                }
                let count = stats.written.load(Ordering::Relaxed);
                if count != written {
                    written = count;
                    last = Instant::now();
                    if !stats.playing.swap(true, Ordering::Relaxed) {
                        *stats.status.lock().expect("status") =
                            format!("{}: Core Audio, {rate} Hz, {channels} ch", info.name);
                        if let Some(r) = ready.take() {
                            let _ = r.send(Ok(()));
                        }
                    }
                }
            }
            Ok(())
        })();
        stats.playing.store(false, Ordering::Relaxed);
        let Err(error) = stream else { return };
        *stats.status.lock().expect("status") = format!("{error}. Retrying every second.");
        if let Some(r) = ready.take() {
            if !cfg.keep_trying {
                let _ = r.send(Err(error));
                return;
            }
            let _ = r.send(Ok(()));
        }
        // Drain at the program rate while disconnected. Do not replay an old cue on recovery.
        let until = Instant::now() + Duration::from_secs(1);
        {
            let mut data = feed.lock().expect("feed");
            data.set_rate(crate::RATE);
            while Instant::now() < until && !stop.load(Ordering::Relaxed) {
                data.fill(&mut silence, 2, start.elapsed().as_secs_f64());
                std::thread::sleep(Duration::from_millis(10));
            }
        }
    }
}
