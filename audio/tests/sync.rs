//! Sound on the picture's timeline: a clip with a click on every 30th frame (half a second in) is
//! decoded and mixed frame by frame on the master clock; each click must land where the video
//! decoder puts that frame, media time * retime stretch (renderer/src/video.rs Frame::time).
//! Needs the ffmpeg binary (FFMPEG_DIR/bin or PATH) to make the clips.

use audio::{Engine, RATE, Route, Source};
use std::path::{Path, PathBuf};
use std::process::Command;

/// Stated tolerance: half a millisecond (a 29.97 frame is 33.4 ms; lip sync is noticed beyond ~15 ms).
const TOLERANCE: f64 = 0.0005;

fn ffmpeg() -> PathBuf {
    std::env::var_os("FFMPEG_DIR")
        .map(|d| Path::new(&d).join("bin").join("ffmpeg"))
        .filter(|p| p.exists() || p.with_extension("exe").exists())
        .unwrap_or_else(|| "ffmpeg".into())
}

/// A clip at `fps` (as num/den) whose frames 15, 45, 75, ... are white and carry a 4 ms 3 kHz click.
fn clip(name: &str, fps: (u32, u32), audio_rate: u32, seconds: f64) -> PathBuf {
    let path = Path::new(env!("CARGO_TARGET_TMPDIR")).join(name);
    let (first, period) = (
        15.0 * fps.1 as f64 / fps.0 as f64,
        30.0 * fps.1 as f64 / fps.0 as f64,
    );
    let status = Command::new(ffmpeg())
        .args(["-y", "-v", "error", "-f", "lavfi", "-i"])
        .arg(format!(
            "color=c=black:s=320x180:r={}/{},format=yuv420p,drawbox=c=white:t=fill:enable='eq(mod(n\\,30)\\,15)'",
            fps.0, fps.1
        ))
        .args(["-f", "lavfi", "-i"])
        .arg(format!(
            "aevalsrc='0.8*sin(2*PI*3000*t)*gte(t\\,{first})*lt(mod(t-{first}\\,{period})\\,0.004)':s={audio_rate}:c=stereo"
        ))
        .args(["-t", &seconds.to_string()])
        .args(["-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac", "-b:a", "192k"])
        .arg(&path)
        .status()
        .expect("run ffmpeg (set FFMPEG_DIR or put ffmpeg on PATH)");
    assert!(status.success(), "ffmpeg failed making {name}");
    path
}

/// Plays `path` from clock time 0 on an output at `rate` and returns the program samples (left).
fn render(path: &Path, rate: (u64, u64), looping: bool, seconds: f64) -> (Vec<f32>, f64, u64) {
    let fps = rate.0 as f64 / rate.1 as f64;
    let source = Source::open(path, fps, looping).expect("open");
    render_source(source, rate, seconds)
}

fn render_source(source: Source, rate: (u64, u64), seconds: f64) -> (Vec<f32>, f64, u64) {
    let fps = rate.0 as f64 / rate.1 as f64;
    let stretch = source.stretch();
    let mut engine = Engine::new(rate);
    let out = engine.add_output(2);
    let id = engine.play(source, 0.0, vec![Route::to(out)]);
    let mut left = Vec::new();
    let mut late = 0;
    for n in 0..(seconds * fps) as u64 {
        late = engine
            .status()
            .iter()
            .find(|s| s.id == id)
            .map_or(late, |s| s.late);
        let len = engine.render(n);
        let (block, _) = engine.block(out);
        left.extend_from_slice(&block[..len]);
        // 7x real time: the decoder naps 25 ms when its half-second ring is full
        std::thread::sleep(std::time::Duration::from_millis(5));
    }
    (left, stretch, late)
}

/// Program times of click onsets (first sample above 0.2 after 100 ms of quiet).
fn clicks(x: &[f32]) -> Vec<f64> {
    let mut found = Vec::new();
    let mut quiet = 0usize;
    for (k, s) in x.iter().enumerate() {
        if s.abs() > 0.2 {
            if quiet > RATE as usize / 10 {
                found.push(k as f64 / RATE as f64);
            }
            quiet = 0;
        } else {
            quiet += 1;
        }
    }
    found
}

fn check(name: &str, media_fps: (u32, u32), audio_rate: u32, rate: (u64, u64), stretch: f64) {
    let path = clip(name, media_fps, audio_rate, 6.0);
    let (left, got_stretch, late) = render(&path, rate, false, 6.5);
    assert_eq!(got_stretch, stretch, "{name}: retime");
    assert_eq!(late, 0, "{name}: decoder fell behind");
    let found = clicks(&left);
    assert_eq!(found.len(), 6, "{name}: clicks at {found:?}");
    let frame = media_fps.1 as f64 / media_fps.0 as f64;
    let mut worst: f64 = 0.0;
    for (i, t) in found.iter().enumerate() {
        let picture = (15 + 30 * i) as f64 * frame * stretch;
        worst = worst.max((t - picture).abs());
    }
    println!(
        "{name}: 6 clicks within {:.3} ms of their frames",
        worst * 1e3
    );
    assert!(
        worst <= TOLERANCE,
        "{name}: click {:.3} ms off its frame",
        worst * 1e3
    );
}

// The church's case: 30.000 fps announcements (538 of 763 videos) into the 29.97 output.
#[test]
fn integer_rate_media_retimed_into_ntsc_output() {
    check("click-30.mp4", (30, 1), 44100, (30000, 1001), 1.001);
}

#[test]
fn ntsc_media_into_ntsc_output() {
    check("click-2997.mp4", (30000, 1001), 48000, (30000, 1001), 1.0);
}

// A looping background keeps its clicks on the picture across the loop points (6 s file, 12.6 s played).
#[test]
fn looping_keeps_the_period() {
    let path = clip("click-loop.mp4", (30, 1), 48000, 6.0);
    let (left, stretch, late) = render(&path, (30000, 1001), true, 12.6);
    assert_eq!(late, 0);
    let found = clicks(&left);
    assert_eq!(found.len(), 13, "clicks at {found:?}");
    let worst = found
        .iter()
        .enumerate()
        .map(|(i, t)| (t - (0.5 + i as f64) * stretch).abs())
        .fold(0.0, f64::max);
    println!(
        "loop: 13 clicks over three passes within {:.3} ms",
        worst * 1e3
    );
    assert!(worst <= TOLERANCE);
}

#[test]
fn a_trimmed_clip_keeps_its_sound_on_the_picture() {
    let path = clip("click-trim.mp4", (30, 1), 48000, 7.0);
    // Replacing a file with a shorter one must not arm sound for a clip the picture rejects.
    assert!(Source::open_clip(&path, 30., true, 0, Some(7500)).is_err());
    assert!(Source::open_clip(&path, 30., false, 7000, Some(7100)).is_err());
    let rate = (30000, 1001);
    for looping in [false, true] {
        let (tx, rx) = std::sync::mpsc::channel();
        let source = Source::open_clip_with_setup(&path, 30000.0 / 1001.0, looping, 3250, Some(4750), move || {
            tx.send(std::thread::current()).unwrap();
        }).unwrap();
        assert_eq!(rx.try_recv().unwrap().name(), Some("audio-decode"));
        let (left, stretch, late) = render_source(source, rate, 4.4);
        assert_eq!(late, 0);
        let found = clicks(&left);
        let expected = [0.25, 1.25, 1.75, 2.75, 3.25, 4.25];
        assert_eq!(found.len(), if looping { 6 } else { 2 }, "clicks at {found:?}");
        for (t, picture) in found.iter().zip(expected) {
            assert!((t - picture * stretch).abs() <= TOLERANCE, "clicks at {found:?}");
        }
    }
}
