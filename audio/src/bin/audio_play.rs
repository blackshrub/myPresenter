//! Plays a media file's audio on the master frame clock, the way the core does: the mixer renders one
//! frame of program audio per tick and a device output follows the device's own clock.
//!
//! Usage: audio_play list
//!        audio_play <file> [--device <id or part of name> | --wav <out.wav>] [--channels 1,2]
//!                   [--gain-db -20] [--rate 29.97|30|59.94|60] [--delay-ms 100] [--seconds N]
//!                   [--loop] [--drift-ppm P]   (--drift-ppm: simulated crystal error, null device)
//! Without --device it plays on the Windows default output. --wav plays into the null device and
//! records what it plays (no sound card needed).

use audio::device::{self, Config, DeviceOut};
use audio::{Engine, Route, Source};
use std::time::{Duration, Instant};

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1))
            .cloned()
    };
    let num = |name: &str, default: f64| {
        opt(name).map_or(default, |v| {
            v.parse()
                .unwrap_or_else(|_| fail(&format!("{name} {v}: not a number")))
        })
    };
    let Some(file) = args.first() else {
        fail("usage: audio_play list | audio_play <file> [--device X | --wav out.wav] ...")
    };
    if file == "list" {
        for d in device::devices().unwrap_or_else(|e| fail(&e)) {
            println!(
                "{}{:<48} {} ch {} Hz  id {}",
                if d.default { "* " } else { "  " },
                d.name,
                d.channels,
                d.rate,
                d.id
            );
        }
        return;
    }
    let rate = match opt("--rate").as_deref().unwrap_or("29.97") {
        "29.97" => (30000, 1001),
        "30" => (30, 1),
        "59.94" => (60000, 1001),
        "60" => (60, 1),
        r => fail(&format!("--rate {r}: use 29.97, 30, 59.94 or 60")),
    };
    let fps = rate.0 as f64 / rate.1 as f64;
    let map: Vec<usize> = opt("--channels")
        .unwrap_or_else(|| "1,2".into())
        .split(',')
        .map(|c| match c.trim().parse::<usize>() {
            Ok(n) if n >= 1 => n - 1,
            _ => fail(&format!("--channels {c}: device channels count from 1")),
        })
        .collect();
    let wav = opt("--wav");
    let cfg = Config {
        device: if wav.is_some() {
            "null".into()
        } else {
            opt("--device").unwrap_or_default()
        },
        map: map.clone(),
        delay: num("--delay-ms", 100.0) / 1e3,
        drift_ppm: num("--drift-ppm", 0.0),
        record: wav.map(Into::into),
        keep_trying: false, // a test tool says at once when the device is missing
    };
    let gain = 10f32.powf(num("--gain-db", -20.0) as f32 / 20.0);

    let source = Source::open(
        std::path::Path::new(file),
        fps,
        args.iter().any(|a| a == "--loop"),
    )
    .unwrap_or_else(|e| fail(&format!("{file}: {e}")));
    println!("source: {}", source.info);
    let seconds = num("--seconds", f64::INFINITY);

    let mut engine = Engine::new(rate);
    let out = engine.add_output(map.len());
    engine.set_output(out, gain, false);
    // the frame clock: frame n is due n * den / num s after start (core/src/clock.rs does the same
    // with a high-resolution waitable timer; a plain sleep is enough for an audio-only check)
    let start = Instant::now();
    let mut device = DeviceOut::open(&cfg, map.len(), start).unwrap_or_else(|e| fail(&e));
    println!("device: {}", device.stats.status.lock().expect("status"));
    let id = engine.play(source, 0.1, vec![Route::to(out)]);
    let cpu = cpu_time::ProcessTime::now();
    let (mut n, mut last_report, mut stop_at) = (0u64, 0.0, f64::INFINITY);
    let mut reported = false;
    loop {
        let due = Duration::from_nanos(
            (n as u128 * rate.1 as u128 * 1_000_000_000 / rate.0 as u128) as u64,
        );
        if let Some(wait) = (start + due).checked_duration_since(Instant::now()) {
            std::thread::sleep(wait);
        }
        let t = due.as_secs_f64();
        let len = engine.render(n);
        let (block, _) = engine.block(out);
        device.push(block, len);
        let status = engine.status();
        if let Some(e) = status
            .iter()
            .find_map(|s| s.error.clone())
            .filter(|_| !reported)
        {
            eprintln!("decode stopped early: {e}");
            reported = true;
        }
        if t - last_report >= 1.0 {
            last_report = t;
            let peaks = engine.take_peaks(out);
            let db: Vec<String> = peaks
                .iter()
                .map(|p| format!("{:6.1}", 20.0 * p.max(1e-6).log10()))
                .collect();
            let media = status.first().map_or(0.0, |s| s.media_time);
            println!(
                "t {t:6.1} s  media {media:6.2} s  peak dBFS [{}]  {}",
                db.join(" "),
                device.stats.summary()
            );
        }
        if (t >= seconds || !status.iter().any(|s| s.id == id) && t > 0.5) && stop_at.is_infinite()
        {
            stop_at = t + cfg.delay + 0.1; // keep the clock running while the device plays out
        }
        if t >= stop_at {
            break;
        }
        n += 1;
    }
    let late = engine.status().first().map_or(0, |s| s.late);
    println!(
        "done: {:.1} s, {} frames; late decode samples {late}; {}; cpu {:.2}% of one core",
        start.elapsed().as_secs_f64(),
        n + 1,
        device.stats.summary(),
        100.0 * cpu.elapsed().as_secs_f64() / start.elapsed().as_secs_f64()
    );
}

fn fail(msg: &str) -> ! {
    eprintln!("{msg}");
    std::process::exit(2)
}
