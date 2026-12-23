//! Announcement loop check (owner, 2026-12-11): a loop of a picture, a video with its own sound and
//! another picture plays by itself over walk-in music, through the core's own path (cue tick, show,
//! cache, renderer, sound) on the master clock in real time, offscreen. It reports and checks:
//! - the loop goes on after each picture's time, after the video when the video ends (not after its
//!   own shorter time), and from the last slide back to the first;
//! - no program frame is black once the first picture is up (pictures and video dissolve);
//! - the music (left channel, 440 Hz) starts over 3 s, fades out over 1 s for the video, holds its
//!   place, and plays on from there over a 1.5 s fade when the video ends; the video's sound (right
//!   channel, 1 kHz) fades in and out over 150 ms. Fade lengths are measured in samples.
//!
//! Usage: loop_check [--segment] [--rate 29.97|30|59.94|60] [--seconds 21]
//! --segment uses native rundown cards. Their known cut time lets the music
//! finish fading before the video's first words, including on the next lap.
//! Makes its media with ffmpeg (FFMPEG_DIR/bin or PATH) in a temporary folder.

use core::clock::FrameClock;
use core::cue::{Command, Cue};
use core::rate::FrameRate;
use core::show::{self, Cache};
use engine::model::{
    Completion, CompletionTarget, Element, Group, Library, PlaylistItem, PlaylistNode,
    Presentation, Screen, Slide,
};
use renderer::AlphaMode;
use std::path::{Path, PathBuf};

const VIDEO_SECONDS: f64 = 4.0;
// Allow the complete music fade-in before the timed fade for the first video.
const FIRST_SECONDS: u32 = 5;

fn main() -> std::process::ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1))
            .cloned()
    };
    let rate: FrameRate = opt("--rate")
        .map_or(Ok(FrameRate::default()), |r| r.parse())
        .unwrap_or_else(|e| fail(&e));
    let seconds: f64 = opt("--seconds")
        .and_then(|s| s.parse().ok())
        .unwrap_or(21.0);
    let dir = std::env::temp_dir().join(format!("mypresenter-loop-check-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap_or_else(|e| fail(&e.to_string()));
    let media = make_media(&dir);
    let lib = library(&media);
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = renderer::Renderer::new(font, false);
    println!("adapter: {}", r.adapter());
    let screen = lib.screens[0].clone();
    let mut out = r.output(screen.width, screen.height);
    let (num, den) = rate.ratio();
    let fps = rate.fps();
    let segment = args.iter().any(|a| a == "--segment");
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("loop")).expect("loop");
    if segment {
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).expect("rundown");
        cue.apply(Command::GoItemId { id: "0".into() }, 0.).expect("first picture");
        cue.refresh_stage_next(0.);
    } else {
        cue.apply(Command::PlayAudio { playlist_id: "walkin".into(), index: 0 }, 0.).expect("music");
    }
    let mut cache = Cache::default();
    cache.warm(&cue.show, std::iter::once(&screen), &mut r);
    let mut mixer = audio::Engine::new((num, den));
    let program = mixer.add_output(2);
    let mut sound = core::sound::Sound::new(mixer, vec![audio::Route::to(program)], fps);
    let (mut left, mut right) = (Vec::new(), Vec::new());
    let mut changes: Vec<(f64, usize)> = Vec::new();
    let mut first_ready = None;
    let mut luma: Vec<(f64, f32, usize)> = Vec::new();
    let mut track: Vec<(f64, f64)> = Vec::new(); // clock time, music seconds played
    let mut need_preload = true;
    let mut clock = FrameClock::new(num, den);
    loop {
        let (n, t) = clock.tick();
        if t >= seconds {
            break;
        }
        if first_ready.is_none() && cache.picture_ready(&cue.show) {
            first_ready = Some(t);
        }
        let events = cache.tick_cue(&mut cue, &mut r, t);
        if !events.is_empty() {
            let index = if segment {
                cue.refresh_stage_next(t);
                events.iter().find_map(|event| match event {
                    core::cue::Event::ItemChanged { id } => id.parse().ok(),
                    _ => None,
                }).expect("card change")
            } else { cue.show.index };
            changes.push((t, index));
            cache.start_warm(&cue.show, std::iter::once(&screen));
            need_preload = true;
        }
        r.update(t);
        let mut wants = cache.sounding(&cue.show);
        if let Some(track) = cue.show.soundtrack(&sound) { wants.push(track); }
        let upcoming = cache.upcoming_sound(&cue, &r, t);
        sound.sync_music(&wants, &r, t, cue.show.pause_segment_music(), upcoming);
        let len = sound.mixer.render(n);
        let (block, _) = sound.mixer.block(program);
        left.extend_from_slice(&block[..len]);
        right.extend_from_slice(&block[len..2 * len]);
        if let Some((_, played, _)) = sound
            .playing()
            .into_iter()
            .find(|(k, ..)| k.starts_with("track:"))
        {
            track.push((t, played));
        }
        let frame = show::frame(&cue.show, &screen, t, fps, &mut cache, &mut r);
        r.render(&mut out, &frame.scene());
        cue.show.drawn(std::mem::take(&mut cache.waiting), t);
        let px = r.read_rgba(&out, AlphaMode::Opaque);
        let mean = px
            .chunks_exact(4)
            .map(|p| 0.2126 * p[0] as f32 + 0.7152 * p[1] as f32 + 0.0722 * p[2] as f32)
            .sum::<f32>()
            / (px.len() / 4) as f32;
        luma.push((t, mean, cue.show.index));
        let margin = std::time::Duration::from_millis(4);
        cache.poll_media(&mut r, clock.time_left().saturating_sub(margin));
        cache.poll_videos(&mut r);
        need_preload |= cache.retire_idle_videos(&cue.show, t, &mut r);
        if need_preload && clock.time_left() > margin * 3 {
            need_preload = !cache.preload(&cue.show, std::iter::once((&screen, &out)), t, fps, &mut r, std::time::Duration::MAX);
        }
    }
    let _ = std::fs::remove_dir_all(&dir);

    let mut failed = Vec::new();
    let mut check = |ok: bool, what: String| {
        println!("{} {what}", if ok { "ok  " } else { "FAIL" });
        if !ok {
            failed.push(what);
        }
    };
    // the loop
    println!("slide changes (clock s, slide): {changes:.3?}");
    let at = |i: usize| changes.get(i).map_or(f64::NAN, |c| c.0);
    let slides: Vec<usize> = changes.iter().map(|c| c.1).collect();
    check(
        slides.starts_with(&[1, 2, 0, 1]),
        format!("order picture, video, picture, back to the first: {slides:?}"),
    );
    // Native cards get their whole dwell time after decoding, even on a cold start.
    let dwell = at(0) - if segment { first_ready.unwrap_or(f64::NAN) } else { 0.0 };
    check(
        (dwell - f64::from(FIRST_SECONDS)).abs() < 0.05,
        format!("the first picture goes on after its {FIRST_SECONDS} s: {dwell:.3} s"),
    );
    let on_video = at(1) - at(0);
    check(
        on_video > VIDEO_SECONDS - 0.1 && on_video < VIDEO_SECONDS + 0.3,
        format!(
            "the video slide goes on when its {VIDEO_SECONDS} s video ends, not after its 2 s: {on_video:.3} s"
        ),
    );
    check(
        (at(2) - at(1) - 2.0).abs() < 0.05,
        format!(
            "the last picture goes back to the first after its 2 s: {:.3} s",
            at(2) - at(1)
        ),
    );
    // the pictures: none black once the first has dissolved in from the empty start (0.3 s)
    let first_up = luma.iter().position(|l| l.1 > 20.0).unwrap_or(luma.len());
    let darkest = luma
        .iter()
        .filter(|l| l.0 > 0.5)
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .copied();
    if let Some((t, l, slide)) = darkest {
        check(
            l > 20.0,
            format!(
                "no black program frame through the loop's changes: darkest mean luma {l:.1} of 255 at {t:.3} s on slide {slide}"
            ),
        );
    }
    check(
        first_up < 10,
        format!("the first picture is up by frame {first_up}"),
    );
    // the sound, in samples (48 kHz program timeline)
    let env = |s: &[f32], period: usize| -> Vec<f32> {
        (0..s.len())
            .map(|i| {
                s[i.saturating_sub(period)..(i + 1).min(s.len())]
                    .iter()
                    .fold(0f32, |m, x| m.max(x.abs()))
            })
            .collect()
    };
    let (music, video) = (env(&left, 110), env(&right, 49));
    let full = music[3 * audio::RATE as usize + 24_000];
    let rate_s = audio::RATE as f64;
    let first =
        |v: &[f32], from: usize, test: &dyn Fn(f32) -> bool| (from..v.len()).find(|&i| test(v[i]));
    let start = first(&music, 0, &|x| x > 0.01 * full).unwrap_or(0);
    let rise = first(&music, start, &|x| x > 0.99 * full).unwrap_or(start) - start;
    check(
        (rise as f64 - 0.98 * 3.0 * rate_s).abs() < 0.01 * rate_s,
        format!("music fades in over 3 s: {rise} samples (1 % to 99 %)"),
    );
    let video_on = first(&video, 0, &|x| x > 0.01 * full).unwrap_or(0);
    let video_full = first(&video, video_on, &|x| x > 0.99 * full).unwrap_or(0);
    let video_down = first(&video, video_full, &|x| x < 0.99 * full).unwrap_or(0);
    let video_off = first(&video, video_down, &|x| x < 0.01 * full).unwrap_or(0);
    let music_down = first(&music, video_on.saturating_sub(if segment { 57_600 } else { 4_800 }),
        &|x| x < 0.99 * full).unwrap_or(0);
    let music_off = first(&music, music_down, &|x| x < 0.01 * full).unwrap_or(0);
    let music_up = first(&music, music_off, &|x| x > 0.01 * full).unwrap_or(0);
    let music_full = first(&music, music_up, &|x| x > 0.99 * full).unwrap_or(0);
    println!(
        "video sound: on at {:.3} s, full after {} samples, fades from {:.3} s over {} samples",
        video_on as f64 / rate_s,
        video_full - video_on,
        video_down as f64 / rate_s,
        video_off - video_down
    );
    println!(
        "music: fades from {:.3} s over {} samples, back from {:.3} s over {} samples",
        music_down as f64 / rate_s,
        music_off - music_down,
        music_up as f64 / rate_s,
        music_full - music_up
    );
    check(
        (video_full - video_on) as f64 > 0.9 * 0.15 * rate_s
            && ((video_full - video_on) as f64) < 1.1 * 0.15 * rate_s,
        format!(
            "the video's sound fades in over 150 ms: {} samples",
            video_full - video_on
        ),
    );
    check(
        (video_off - video_down) as f64 > 0.8 * 0.15 * rate_s
            && ((video_off - video_down) as f64) < 1.1 * 0.15 * rate_s,
        format!("and out over 150 ms: {} samples", video_off - video_down),
    );
    if segment {
        let overlap = music.iter().zip(&video).filter(|(m, v)| **m > full * 0.05 && **v > full * 0.05).count();
        check(music_off <= video_on && video_on - music_off < 4_800 && overlap == 0,
            format!("music fades before the video on each lap: {overlap} overlapping samples above 5%"));
    } else {
        check(music_down.abs_diff(video_on) < 2_000,
            format!("the music fades as the video's sound starts: {} samples apart", music_down as i64 - video_on as i64));
    }
    check(
        (music_off - music_down) as f64 > 0.97 * rate_s
            && ((music_off - music_down) as f64) < 1.0 * rate_s,
        format!(
            "the music fades out over 1 s: {} samples (99 % to 1 %)",
            music_off - music_down
        ),
    );
    check(
        music_up >= video_down && music_up < video_off + 4_000,
        format!(
            "the music comes back as the video's sound ends: {} samples after",
            music_up as i64 - video_down as i64
        ),
    );
    check(
        (music_full - music_up) as f64 > 0.97 * 1.5 * rate_s
            && ((music_full - music_up) as f64) < 1.5 * rate_s,
        format!(
            "over 1.5 s: {} samples (1 % to 99 %)",
            music_full - music_up
        ),
    );
    let paused: Vec<f64> = track
        .iter()
        .filter(|(t, _)| {
            *t * rate_s > music_off as f64 + 3_200.0 && *t * rate_s < music_up as f64 - 3_200.0
        })
        .map(|p| p.1)
        .collect();
    let still = paused.windows(2).all(|w| w[0] == w[1]);
    let after = track
        .iter()
        .find(|(t, _)| *t * rate_s > music_up as f64 + 3_200.0)
        .map_or(f64::NAN, |p| p.1);
    let held = paused.first().copied().unwrap_or(f64::NAN);
    check(
        still && !paused.is_empty(),
        format!("the music holds its place while paused: {held:.3} s of it played"),
    );
    check(
        after > held && after - held < 0.2,
        format!("and plays on from there: {after:.3} s a frame after it came back"),
    );
    if !failed.is_empty() {
        eprintln!("{} checks failed", failed.len());
        return std::process::ExitCode::FAILURE;
    }
    std::process::ExitCode::SUCCESS
}

struct Media {
    first: PathBuf,
    video: PathBuf,
    last: PathBuf,
    music: PathBuf,
}

fn make_media(dir: &Path) -> Media {
    let ffmpeg = std::env::var_os("FFMPEG_DIR")
        .map(|d| Path::new(&d).join("bin").join("ffmpeg"))
        .filter(|p| p.exists() || p.with_extension("exe").exists())
        .unwrap_or_else(|| "ffmpeg".into());
    let run = |args: &[&str], out: &Path| {
        let ok = std::process::Command::new(&ffmpeg)
            .args(["-y", "-v", "error"])
            .args(args)
            .arg(out)
            .status()
            .is_ok_and(|s| s.success());
        if !ok {
            fail(&format!("ffmpeg could not make {}", out.display()));
        }
    };
    let m = Media {
        first: dir.join("first.png"),
        video: dir.join("bars.mp4"),
        last: dir.join("last.png"),
        music: dir.join("music.wav"),
    };
    run(
        &[
            "-f",
            "lavfi",
            "-i",
            "color=c=0xC04030:s=1280x720",
            "-frames:v",
            "1",
        ],
        &m.first,
    );
    run(
        &[
            "-f",
            "lavfi",
            "-i",
            "color=c=0x3060C0:s=1280x720",
            "-frames:v",
            "1",
        ],
        &m.last,
    );
    let d = VIDEO_SECONDS.to_string();
    // colour bars with a 1 kHz tone on the right channel only
    run(
        &[
            "-f",
            "lavfi",
            "-i",
            &format!("testsrc2=s=1280x720:r=30:d={d}"),
            "-f",
            "lavfi",
            "-i",
            &format!("aevalsrc=0|0.5*sin(2*PI*1000*t):s=48000:d={d}"),
            "-c:v",
            "libx264",
            "-preset",
            "ultrafast",
            "-pix_fmt",
            "yuv420p",
            "-c:a",
            "aac",
            "-b:a",
            "192k",
            "-shortest",
        ],
        &m.video,
    );
    // walk-in music: 440 Hz on the left channel only
    run(
        &[
            "-f",
            "lavfi",
            "-i",
            "aevalsrc=0.5*sin(2*PI*440*t)|0:s=48000:d=60",
        ],
        &m.music,
    );
    m
}

fn library(m: &Media) -> Library {
    use engine::model::{Item, Rundown, RundownSegment, SegmentMedia};
    let path = |p: &Path| p.to_string_lossy().into_owned();
    let full = [0.0, 0.0, 1920.0, 1080.0];
    let slide = |id: &str, element: Element, target: CompletionTarget| Slide {
        id: id.into(),
        enabled: true,
        size: [1920.0, 1080.0],
        elements: vec![element],
        completion: Some(Completion {
            target,
            seconds: if id == "first" { f64::from(FIRST_SECONDS) } else { 2.0 },
        }),
        ..Default::default()
    };
    let image = |p: &Path| Element::Image { group: String::new(),
        name: String::new(),
        rect: full,
        path: path(p),
        opacity: 1.0,
    };
    Library {
        rundowns: vec![Rundown {
            id: "service".into(),
            segments: vec![RundownSegment {
                id: "news".into(),
                media: Some(SegmentMedia {
                    advance: Some(true), seconds: 2, repeat: true,
                    music_tracks: vec![path(&m.music)], ..Default::default()
                }),
                after: [&m.first, &m.video, &m.last].into_iter().enumerate().map(|(i, source)| Item {
                    id: i.to_string(), operator_note: String::new(), plan: Default::default(),
                    kind: PlaylistItem::Media {
                        name: i.to_string(), path: path(source), standalone: true,
                        display_preset_id: None, display_override: None,
                        playback: (i == 0).then_some(engine::model::MediaPlayback {
                            on_end: engine::model::MediaEnd::Next, image_seconds: Some(FIRST_SECONDS),
                            ..Default::default()
                        }),
                    },
                }).collect(),
                ..Default::default()
            }],
            ..Default::default()
        }],
        presentations: vec![Presentation {
            id: "loop".into(),
            name: "Loop".into(),
            library: "Others".into(),
            groups: vec![Group {
                id: "g".into(),
                name: "Group".into(),
                color: None,
                slides: vec![
                    slide("first", image(&m.first), CompletionTarget::Next),
                    slide(
                        "video",
                        Element::Video {
                            name: String::new(),
                            rect: full,
                            path: path(&m.video),
                            opacity: 1.0,
                            looping: false,
                        },
                        CompletionTarget::Next,
                    ),
                    slide("last", image(&m.last), CompletionTarget::First),
                ],
            }],
            ..Default::default()
        }],
        audio_playlists: vec![PlaylistNode {
            id: "walkin".into(),
            name: "Walk-in".into(),
            children: vec![],
            items: vec![PlaylistItem::Media {
                name: "music".into(),
                path: path(&m.music),
                standalone: false, display_preset_id: None, display_override: None, playback: None,
            }],
        }],
        screens: vec![Screen {
            id: "program".into(),
            name: "Program".into(),
            output: "none".into(),
            width: 640,
            height: 360,
            fps: 30.0,
            ..Default::default()
        }],
        ..Default::default()
    }
}

fn fail(msg: &str) -> ! {
    eprintln!("{msg}");
    std::process::exit(2)
}
