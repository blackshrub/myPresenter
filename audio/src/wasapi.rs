//! WASAPI shared mode, event driven, in the endpoint's own mix format (32-bit float at its rate and
//! channel count), so the Windows audio engine neither converts nor resamples our stream and other
//! programs (vMix) keep using the device. When to hear each frame comes from IAudioClock (device
//! position paired with a QPC time) plus the stream latency, as cpal 0.18 does.
//! A lost device (USB unplugged, Focusrite power-cycled) is reopened every second; meanwhile the feed
//! keeps consuming in real time, so the sound comes back on the picture's timeline.

use crate::device::{Config, DeviceInfo, Feed, Stats};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::SyncSender;
use std::time::{Duration, Instant};
use wasapi::{DeviceEnumerator, Direction, SampleType, StreamMode, WaveFormat, initialize_mta};

fn text(e: wasapi::WasapiError) -> String {
    e.to_string()
}

pub fn devices() -> Result<Vec<DeviceInfo>, String> {
    let _ = initialize_mta();
    let enumerator = DeviceEnumerator::new().map_err(text)?;
    let default = enumerator
        .get_default_device(Direction::Render)
        .and_then(|d| d.get_id())
        .ok();
    let mut list = Vec::new();
    for device in &enumerator
        .get_device_collection(Direction::Render)
        .map_err(text)?
    {
        let device = device.map_err(text)?;
        let id = device.get_id().map_err(text)?;
        let format = device
            .get_iaudioclient()
            .and_then(|c| c.get_mixformat())
            .map_err(text)?;
        list.push(DeviceInfo {
            default: default.as_deref() == Some(id.as_str()),
            name: device.get_friendlyname().map_err(text)?,
            channels: format.get_nchannels() as usize,
            rate: format.get_samplespersec(),
            id,
        });
    }
    Ok(list)
}

pub fn run(
    mut feed: Feed,
    cfg: &Config,
    clock_start: Instant,
    stats: &Stats,
    stop: &AtomicBool,
    ready: SyncSender<Result<(), String>>,
) {
    let _ = initialize_mta();
    pro_audio_priority();
    let mut ready = Some(ready);
    let mut pinned = None;
    while !stop.load(Ordering::Relaxed) {
        let Err(e) = stream(&mut feed, cfg, clock_start, stats, stop, &mut ready, &mut pinned) else {
            return;
        };
        stats.playing.store(false, Ordering::Relaxed);
        if let Some(r) = ready.take() {
            if !cfg.keep_trying {
                let _ = r.send(Err(e)); // the first open failed: tell the caller
                return;
            }
            let _ = r.send(Ok(())); // the caller goes on; the device joins when it appears
        }
        *stats.status.lock().expect("status") = format!("{e}; retrying every second");
        // keep the program timeline moving while the device is away
        let until = Instant::now() + Duration::from_secs(1);
        let mut dummy = vec![0.0f32; 480 * 2];
        while Instant::now() < until && !stop.load(Ordering::Relaxed) {
            feed.fill(&mut dummy, 2, clock_start.elapsed().as_secs_f64());
            std::thread::sleep(Duration::from_millis(10));
        }
    }
}

fn stream(
    feed: &mut Feed,
    cfg: &Config,
    clock_start: Instant,
    stats: &Stats,
    stop: &AtomicBool,
    ready: &mut Option<SyncSender<Result<(), String>>>,
    pinned: &mut Option<String>,
) -> Result<(), String> {
    let enumerator = DeviceEnumerator::new().map_err(text)?;
    let device = if cfg.device.is_empty() {
        enumerator
            .get_default_device(Direction::Render)
            .map_err(text)?
    } else {
        let id = if let Some(id) = pinned {
            id
        } else {
            let mut candidates = Vec::new();
            for d in &enumerator.get_device_collection(Direction::Render).map_err(text)? {
                let d = d.map_err(text)?;
                candidates.push((d.get_id().map_err(text)?, d.get_friendlyname().unwrap_or_default()));
            }
            pinned.insert(crate::device::wasapi_id(&candidates, &cfg.device)?)
        };
        enumerator.get_device(id).map_err(text)?
    };
    let name = device.get_friendlyname().map_err(text)?;
    let mut client = device.get_iaudioclient().map_err(text)?;
    let mix = client.get_mixformat().map_err(text)?;
    let (rate, channels) = (mix.get_samplespersec(), mix.get_nchannels() as usize);
    let format = WaveFormat::new(
        32,
        32,
        SampleType::Float,
        rate as usize,
        channels,
        Some(mix.get_dwchannelmask()),
    );
    let (period, _) = client.get_device_period().map_err(text)?;
    // two engine periods of buffer (20 ms by default): room for one late wake-up
    let mode = |autoconvert| StreamMode::EventsShared {
        autoconvert,
        buffer_duration_hns: period * 2,
    };
    if client
        .initialize_client(&format, Direction::Render, mode(false), None)
        .is_err()
    {
        // a mix format that is not float: let Windows convert (it would anyway in shared mode)
        client = device.get_iaudioclient().map_err(text)?;
        client
            .initialize_client(&format, Direction::Render, mode(true), None)
            .map_err(text)?;
    }
    let event = client.set_get_eventhandle().map_err(text)?;
    let render = client.get_audiorenderclient().map_err(text)?;
    let clock = client.get_audioclock().map_err(text)?;
    let frequency = clock.get_frequency().map_err(text)? as f64;
    let latency = client.get_stream_latency().map_err(text)? as f64 * 1e-7;
    let buffer = client.get_buffer_size().map_err(text)? as usize;
    feed.set_rate(rate);
    if cfg.map.iter().any(|&c| c >= channels) {
        return Err(format!(
            "{name} has {channels} channels; map {:?} goes past them",
            cfg.map
        ));
    }
    stats.playing.store(true, Ordering::Relaxed);
    *stats.status.lock().expect("status") = format!(
        "{name}: WASAPI shared, {rate} Hz, {channels} ch, buffer {:.1} ms, stream latency {:.1} ms",
        buffer as f64 * 1e3 / rate as f64,
        latency * 1e3
    );
    let mut samples = vec![0.0f32; buffer * channels];
    let mut bytes = Vec::with_capacity(buffer * channels * 4);
    let mut written = 0u64;
    let mut write = |feed: &mut Feed, frames: usize, written: &mut u64| -> Result<(), String> {
        let (position, qpc) = if *written == 0 {
            (0, now_qpc())
        } else {
            clock.get_position().map_err(text)?
        };
        let now = Instant::now();
        // QPC-time of the device position, in 100 ns units like IAudioClock reports it
        let age = (now_qpc().saturating_sub(qpc)) as f64 * 1e-7;
        let queued = *written as f64 / rate as f64 - position as f64 / frequency;
        let play_at = (now - clock_start).as_secs_f64() - age + queued.max(0.0) + latency;
        let out = &mut samples[..frames * channels];
        feed.fill(out, channels, play_at);
        bytes.clear();
        bytes.extend(out.iter().flat_map(|s| s.to_le_bytes()));
        render.write_to_device(&bytes, None).map_err(text)?;
        *written += frames as u64;
        Ok(())
    };
    write(feed, buffer, &mut written)?; // start with a full buffer, as the WASAPI docs advise
    client.start_stream().map_err(text)?;
    if let Some(r) = ready.take() {
        let _ = r.send(Ok(()));
    }
    while !stop.load(Ordering::Relaxed) {
        event
            .wait_for_event(1000)
            .map_err(|_| format!("{name}: no buffer event for 1 s"))?;
        let frames = client.get_available_space_in_frames().map_err(text)? as usize;
        if frames > 0 {
            write(feed, frames, &mut written)?;
        }
    }
    let _ = client.stop_stream();
    Ok(())
}

/// QueryPerformanceCounter in 100 ns units (IAudioClock's QPC position unit).
fn now_qpc() -> u64 {
    use windows_sys::Win32::System::Performance::{
        QueryPerformanceCounter, QueryPerformanceFrequency,
    };
    let (mut count, mut freq) = (0i64, 0i64);
    // SAFETY: plain Win32 calls writing into the two locals.
    unsafe {
        QueryPerformanceCounter(&mut count);
        QueryPerformanceFrequency(&mut freq);
    }
    (count as i128 * 10_000_000 / freq.max(1) as i128) as u64
}

/// Registers the thread with MMCSS as "Pro Audio", so the scheduler runs it ahead of normal work.
fn pro_audio_priority() {
    use windows_sys::Win32::System::Threading::AvSetMmThreadCharacteristicsW;
    let name: Vec<u16> = "Pro Audio\0".encode_utf16().collect();
    let mut index = 0u32;
    // SAFETY: the name is NUL-terminated; the handle lives as long as the thread, as intended.
    unsafe { AvSetMmThreadCharacteristicsW(name.as_ptr(), &mut index) };
}
