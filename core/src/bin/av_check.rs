//! A/V sync check. Plays a clip whose frames 15, 45, 75, ... are white and carry a 4 ms click, in
//! real time on the master clock, through the video decoder the renderer uses (what the core shows)
//! and the audio mixer, and reports for each flash when the picture changed and when its click plays
//! on the program timeline. With --ndi both also go out as the NDI source "myPresenter av-check" and
//! come back through an NDI receiver on this machine, which compares their timecodes. With --start
//! the clip opens only at that clock time, as a cue does mid-service: the sound is armed and starts
//! at the video's epoch (the clock time its first frame is shown).
//!
//! Usage: av_check [clip] [--rate 29.97|30|59.94|60] [--ndi] [--start <seconds>]
//! Without a clip it makes one with ffmpeg (FFMPEG_DIR/bin or PATH): 30 fps H.264 with 44.1 kHz
//! AAC, the church's common case (retimed 1000/1001 into 29.97).

use core::clock::FrameClock;
use core::rate::FrameRate;
use renderer::ndi::{Ndi, Received};
use renderer::video::{Pixels, VideoSource};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

/// Program timeline and NDI: a click must be within 1 ms of its frame (a frame is 33.4 ms).
const TOLERANCE_MS: f64 = 1.0;
const NAME: &str = "myPresenter av-check";

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let rate: FrameRate = args
        .iter()
        .position(|a| a == "--rate")
        .and_then(|i| args.get(i + 1))
        .map_or(Ok(FrameRate::default()), |r| r.parse())
        .unwrap_or_else(|e| fail(&e));
    let use_ndi = args.iter().any(|a| a == "--ndi");
    let clip = args
        .first()
        .filter(|a| !a.starts_with("--"))
        .map(PathBuf::from)
        .unwrap_or_else(make_clip);
    let start: f64 = args
        .iter()
        .position(|a| a == "--start")
        .and_then(|i| args.get(i + 1))
        .map_or(0.0, |s| {
            s.parse().unwrap_or_else(|_| fail("--start <seconds>"))
        });
    let (num, den) = rate.ratio();
    let fps = rate.fps();
    let mut mixer = audio::Engine::new((num, den));
    let out = mixer.add_output(2);
    let ndi = use_ndi.then(|| Ndi::load().unwrap_or_else(|e| fail(&e)));

    let received = Mutex::new(Vec::new());
    let stop = AtomicBool::new(false);
    let (flashes, clicks, stamped) = std::thread::scope(|scope| {
        if let Some(ndi) = &ndi {
            scope.spawn(|| {
                let _ = ndi.receive(NAME, 40_000, |f| {
                    received.lock().expect("received").push(f);
                    !stop.load(Ordering::Relaxed)
                });
            });
        }
        let sender = ndi.as_ref().map(|n| n.sender(NAME, false).unwrap_or_else(|e| fail(e)));
        if sender.is_some() {
            std::thread::sleep(std::time::Duration::from_secs(2)); // let the receiver connect
        }
        // until the clip opens: black 320x180 frames and silence
        let (mut w, mut h) = (320u32, 180u32);
        let mut uyvy: Vec<u8> = [128u8, 16, 128, 16].repeat((w * h / 2) as usize);
        let mut video: Option<VideoSource> = None;
        let mut armed: Option<u64> = None;
        let (mut flashes, mut clicks) = (Vec::new(), Vec::new());
        // the same events by the timecodes the NDI frames carry (checkable without an NDI runtime)
        let (mut flash_tc, mut click_tc) = (Vec::new(), Vec::new());
        let (mut bright, mut quiet) = (false, usize::MAX);
        let mut clock = FrameClock::new(num, den);
        loop {
            let (n, t) = clock.tick();
            if video.is_none() && t >= start {
                // opening blocks (the clock skips ahead meanwhile), as a cue opened mid-run would
                let v = VideoSource::open(&clip, fps, None).unwrap_or_else(|e| fail(&e));
                let source = audio::Source::open(&clip, fps, false).unwrap_or_else(|e| fail(&e));
                println!(
                    "video: {}\naudio: {}\noutput: {rate} fps; clip opened at clock {t:.3} s",
                    v.info, source.info
                );
                (w, h) = v.size;
                uyvy = vec![0; (w * h * 2) as usize];
                armed = Some(mixer.arm(source, vec![audio::Route::to(out)]));
                video = Some(v);
            }
            if let Some(v) = video.as_mut() {
                if let Some(f) = v.frame_at(t) {
                    let Pixels::Nv12 { y, uv } = &f.pixels else {
                        fail("expected a software-decoded NV12 frame")
                    };
                    let luma = y.iter().map(|&v| v as u64).sum::<u64>() / y.len() as u64;
                    if luma > 128 && !bright {
                        flashes.push(t);
                        flash_tc.push(video_timecode(&clock, n) as f64 * 1e-7);
                    }
                    bright = luma > 128;
                    nv12_to_uyvy(y, uv, w as usize, h as usize, &mut uyvy);
                }
                // the sound starts where the picture did: the video's epoch
                if let (Some(id), Some(epoch)) = (armed, v.epoch()) {
                    mixer.start(id, epoch);
                    println!("first frame shown at clock {epoch:.3} s; sound starts there");
                    armed = None;
                }
                if t > v.epoch().unwrap_or(t) + 6.2 {
                    // the last click is at 5.5 s (x1.001); the video loops and flashes again at 6.5 s
                    break;
                }
            }
            let len = mixer.render(n);
            let (block, _) = mixer.block(out);
            let first = mixer.position() - len as u64;
            for (i, s) in block[..len].iter().enumerate() {
                if s.abs() > 0.2 {
                    if quiet > audio::RATE as usize / 10 {
                        clicks.push((first + i as u64) as f64 / audio::RATE as f64);
                        click_tc.push(
                            mixer.block_timecode() as f64 * 1e-7 + i as f64 / audio::RATE as f64,
                        );
                    }
                    quiet = 0;
                } else {
                    quiet = quiet.saturating_add(1);
                }
            }
            if let Some(s) = &sender {
                // explicit clock timecodes: the frame's due time, the block's first sample
                s.send_uyva(&uyvy, w, h, rate.ndi(), false, video_timecode(&clock, n));
                s.send_audio(block, 2, len, mixer.block_timecode());
            }
        }
        if sender.is_some() {
            std::thread::sleep(std::time::Duration::from_millis(500));
        }
        stop.store(true, Ordering::Relaxed);
        (flashes, clicks, (flash_tc, click_tc))
    });

    let mut ok = report("program timeline", &flashes, &clicks);
    ok &= report("NDI timecodes as sent", &stamped.0, &stamped.1);
    if ndi.is_some() {
        let frames = received.into_inner().expect("received");
        let (mut flashes, mut clicks) = (Vec::new(), Vec::new());
        let (mut bright, mut quiet) = (false, usize::MAX);
        for f in &frames {
            match f {
                Received::Video {
                    timecode, pixels, ..
                } => {
                    let red = pixels.iter().step_by(4).map(|&v| v as u64).sum::<u64>()
                        / (pixels.len() as u64 / 4).max(1);
                    if red > 128 && !bright {
                        flashes.push(*timecode as f64 * 1e-7);
                    }
                    bright = red > 128;
                }
                Received::Audio {
                    timecode,
                    sample_rate,
                    samples,
                    planar,
                    ..
                } => {
                    for (i, s) in planar[..*samples].iter().enumerate() {
                        if s.abs() > 0.2 {
                            if quiet > *sample_rate as usize / 10 {
                                let at = *timecode as f64 * 1e-7 + i as f64 / *sample_rate as f64;
                                clicks.push(at);
                            }
                            quiet = 0;
                        } else {
                            quiet = quiet.saturating_add(1);
                        }
                    }
                }
            }
        }
        let video_frames = frames
            .iter()
            .filter(|f| matches!(f, Received::Video { .. }))
            .count();
        println!(
            "NDI received {video_frames} video and {} audio frames",
            frames.len() - video_frames
        );
        ok &= report("NDI timecodes (as a receiver sees them)", &flashes, &clicks);
    }
    if !ok {
        std::process::exit(1);
    }
}

/// Prints each flash/click pair; true when all are within the tolerance.
fn report(what: &str, flashes: &[f64], clicks: &[f64]) -> bool {
    let pairs = flashes.len().min(clicks.len());
    let mut worst: f64 = 0.0;
    for (f, c) in flashes.iter().zip(clicks) {
        worst = worst.max((c - f).abs() * 1e3);
    }
    let ok = pairs >= 5 && worst <= TOLERANCE_MS;
    println!(
        "{what}: {} flashes, {} clicks; click - picture: {} -> worst {worst:.3} ms, {}",
        flashes.len(),
        clicks.len(),
        flashes
            .iter()
            .zip(clicks)
            .map(|(f, c)| format!("{:+.3}", (c - f) * 1e3))
            .collect::<Vec<_>>()
            .join(" "),
        if ok { "PASS" } else { "FAIL" }
    );
    ok
}

/// Frame n's NDI timecode: its due time on the clock in 100 ns units.
fn video_timecode(clock: &FrameClock, n: u64) -> i64 {
    (clock.due(n).as_nanos() / 100) as i64
}

fn nv12_to_uyvy(y: &[u8], uv: &[u8], w: usize, h: usize, out: &mut [u8]) {
    for row in 0..h {
        for x in (0..w).step_by(2) {
            let c = (row / 2) * w + x; // interleaved U,V at half resolution
            let o = (row * w + x) * 2;
            out[o..o + 4].copy_from_slice(&[uv[c], y[row * w + x], uv[c + 1], y[row * w + x + 1]]);
        }
    }
}

/// The 6 s check clip: black 320x180 at 30 fps, frames 15, 45, ... white with a 3 kHz click.
fn make_clip() -> PathBuf {
    let path = std::env::temp_dir().join("mypresenter-av-check-30fps.mp4");
    let ffmpeg = std::env::var_os("FFMPEG_DIR")
        .map(|d| Path::new(&d).join("bin").join("ffmpeg"))
        .filter(|p| p.exists() || p.with_extension("exe").exists())
        .unwrap_or_else(|| "ffmpeg".into());
    let status = std::process::Command::new(&ffmpeg)
        .args(["-y", "-v", "error", "-f", "lavfi", "-i"])
        .arg("color=c=black:s=320x180:r=30,format=yuv420p,drawbox=c=white:t=fill:enable='eq(mod(n\\,30)\\,15)'")
        .args(["-f", "lavfi", "-i"])
        .arg("aevalsrc='0.8*sin(2*PI*3000*t)*gte(t\\,0.5)*lt(mod(t-0.5\\,1)\\,0.004)':s=44100:c=stereo")
        .args(["-t", "6", "-c:v", "libx264", "-preset", "ultrafast", "-c:a", "aac", "-b:a", "192k"])
        .arg(&path)
        .status()
        .unwrap_or_else(|e| fail(&format!("run {}: {e}", ffmpeg.display())));
    if !status.success() {
        fail("ffmpeg could not make the check clip");
    }
    path
}

fn fail(msg: &str) -> ! {
    eprintln!("{msg}");
    std::process::exit(2)
}
