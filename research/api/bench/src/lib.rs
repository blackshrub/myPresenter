//! Shared pieces of the API research benches: protobuf mirror of the model, live-show messages,
//! a counting allocator for heap measurements, and small timing helpers.

use engine::model as m;
use serde::{Deserialize, Serialize};
use std::alloc::{GlobalAlloc, Layout, System};
use std::sync::atomic::{AtomicUsize, Ordering::Relaxed};
use std::time::Instant;

pub mod pb;

/// Live heap bytes, so a bench can report what a data structure costs in memory.
pub struct Counting;
pub static HEAP: AtomicUsize = AtomicUsize::new(0);
unsafe impl GlobalAlloc for Counting {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        HEAP.fetch_add(l.size(), Relaxed);
        unsafe { System.alloc(l) }
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        HEAP.fetch_sub(l.size(), Relaxed);
        unsafe { System.dealloc(p, l) }
    }
    unsafe fn realloc(&self, p: *mut u8, l: Layout, n: usize) -> *mut u8 {
        HEAP.fetch_add(n, Relaxed);
        HEAP.fetch_sub(l.size(), Relaxed);
        unsafe { System.realloc(p, l, n) }
    }
}
pub fn heap() -> usize {
    HEAP.load(Relaxed)
}

pub const LIBRARY: &str = "/scratch/work/pp-tools/library.json";
/// The median-sized song in the real library (8.3 KB JSON, 9 slides).
pub const MEDIAN_SONG: &str = "91b153cd-e588-4a9b-9aa0-1f53d5a08822";

pub fn load_presentations() -> Vec<m::Presentation> {
    let bytes = std::fs::read(LIBRARY).expect("library.json");
    serde_json::from_slice::<m::Library>(&bytes).unwrap().presentations
}

/// Median of `runs` timings of `f`, in microseconds.
pub fn time_us<T>(runs: usize, mut f: impl FnMut() -> T) -> f64 {
    let mut v: Vec<f64> = (0..runs)
        .map(|_| {
            let t = Instant::now();
            std::hint::black_box(f());
            t.elapsed().as_secs_f64() * 1e6
        })
        .collect();
    v.sort_by(|a, b| a.partial_cmp(b).unwrap());
    v[v.len() / 2]
}

pub fn percentiles(mut ns: Vec<u64>) -> String {
    ns.sort_unstable();
    let p = |q: f64| ns[((ns.len() as f64 - 1.0) * q) as usize] as f64 / 1000.0;
    format!(
        "p50 {:6.1} us  p90 {:6.1}  p99 {:6.1}  p99.9 {:7.1}  max {:8.1}  (n={})",
        p(0.5), p(0.9), p(0.99), p(0.999), p(1.0), ns.len()
    )
}

/// User + system CPU seconds of a process (`pid` 0 = this process).
#[cfg(unix)]
pub fn cpu_seconds(pid: u32) -> f64 {
    let path = if pid == 0 { "/proc/self/stat".to_string() } else { format!("/proc/{pid}/stat") };
    let s = std::fs::read_to_string(path).unwrap();
    let f: Vec<&str> = s.rsplit(')').next().unwrap().split_whitespace().collect();
    let tick = unsafe { libc::sysconf(libc::_SC_CLK_TCK) } as f64;
    (f[11].parse::<f64>().unwrap() + f[12].parse::<f64>().unwrap()) / tick
}

/// User + system CPU seconds of a process (`pid` 0 = this process). Windows accounts CPU time
/// per scheduler tick (about 15.6 ms), so short runs are coarse.
#[cfg(windows)]
pub fn cpu_seconds(pid: u32) -> f64 {
    use windows_sys::Win32::Foundation::{CloseHandle, FILETIME};
    use windows_sys::Win32::System::Threading::{GetCurrentProcess, GetProcessTimes, OpenProcess, PROCESS_QUERY_LIMITED_INFORMATION};
    let secs = |f: FILETIME| ((f.dwHighDateTime as u64) << 32 | f.dwLowDateTime as u64) as f64 * 1e-7;
    unsafe {
        let h = if pid == 0 { GetCurrentProcess() } else { OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) };
        assert!(!h.is_null(), "OpenProcess({pid}) failed");
        let z = FILETIME { dwLowDateTime: 0, dwHighDateTime: 0 };
        let (mut c, mut e, mut k, mut u) = (z, z, z, z);
        let ok = GetProcessTimes(h, &mut c, &mut e, &mut k, &mut u);
        if pid != 0 {
            CloseHandle(h);
        }
        assert!(ok != 0, "GetProcessTimes({pid}) failed");
        secs(k) + secs(u)
    }
}

/// System-wide monotonic seconds, comparable between processes on one machine.
#[cfg(unix)]
pub fn mono() -> f64 {
    let mut t = libc::timespec { tv_sec: 0, tv_nsec: 0 };
    unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut t) };
    t.tv_sec as f64 + t.tv_nsec as f64 * 1e-9
}

/// System-wide monotonic seconds, comparable between processes on one machine.
#[cfg(windows)]
pub fn mono() -> f64 {
    use windows_sys::Win32::System::Performance::{QueryPerformanceCounter, QueryPerformanceFrequency};
    let (mut c, mut f) = (0i64, 0i64);
    unsafe {
        QueryPerformanceCounter(&mut c);
        QueryPerformanceFrequency(&mut f);
    }
    c as f64 / f as f64
}

// ---- Live-show messages (serde side; the protobuf side is pb::Event / pb::Command) ----

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Event {
    pub seq: u64,
    #[serde(flatten)]
    pub kind: EventKind,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum EventKind {
    SlideChanged { presentation_id: String, index: u32, slide_id: String, at: f64, transition: String, duration: f32 },
    TimerTick { timers: Vec<TimerState> },
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct TimerState {
    pub id: String,
    pub remaining: f64,
    pub running: bool,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Command {
    pub id: u64,
    pub method: String,
    pub presentation_id: String,
    pub index: u32,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Ack {
    pub id: u64,
    pub seq: u64,
}

pub fn slide_changed(seq: u64) -> Event {
    Event {
        seq,
        kind: EventKind::SlideChanged {
            presentation_id: MEDIAN_SONG.into(),
            index: 3,
            slide_id: "863fcbfa-b0b0-4e68-9548-21dbd5f81134".into(),
            at: 5321.0334,
            transition: "dissolve".into(),
            duration: 0.3,
        },
    }
}

/// Two running timers, as the 10 Hz tick carries them during a service.
pub fn timer_tick(seq: u64) -> Event {
    Event {
        seq,
        kind: EventKind::TimerTick {
            timers: vec![
                TimerState { id: "24334c97-af0d-42aa-8636-3759d498e859".into(), remaining: 1834.4, running: true },
                TimerState { id: "11c58c56-c90e-4067-85ce-fb8cefb699b3".into(), remaining: 2400.0, running: false },
            ],
        },
    }
}

pub fn go_command(id: u64) -> Command {
    Command { id, method: "go".into(), presentation_id: MEDIAN_SONG.into(), index: 4 }
}

pub fn to_pb_event(e: &Event) -> pb::Event {
    use pb::event::Kind;
    let kind = match &e.kind {
        EventKind::SlideChanged { presentation_id, index, slide_id, at, transition, duration } => {
            Kind::SlideChanged(pb::SlideChanged {
                presentation_id: presentation_id.clone(),
                index: *index,
                slide_id: slide_id.clone(),
                at: *at,
                transition: transition.clone(),
                duration: *duration,
            })
        }
        EventKind::TimerTick { timers } => Kind::TimerTick(pb::TimerTick {
            timers: timers
                .iter()
                .map(|t| pb::TimerState { id: t.id.clone(), remaining: t.remaining, running: t.running })
                .collect(),
        }),
    };
    pb::Event { seq: e.seq, kind: Some(kind) }
}

// ---- model -> protobuf ----

fn tr(t: &Option<m::Transition>) -> Option<pb::Transition> {
    t.as_ref().map(|t| pb::Transition { name: t.name.clone(), duration: t.duration })
}

pub fn to_pb(p: &m::Presentation) -> pb::Presentation {
    pb::Presentation {
        id: p.id.clone(),
        name: p.name.clone(),
        library: p.library.clone(),
        groups: p
            .groups
            .iter()
            .map(|g| pb::Group {
                id: g.id.clone(),
                name: g.name.clone(),
                color: g.color.map(|c| c.to_vec()).unwrap_or_default(),
                slides: g.slides.iter().map(slide).collect(),
            })
            .collect(),
        arrangements: p
            .arrangements
            .iter()
            .map(|a| pb::Arrangement { id: a.id.clone(), name: a.name.clone(), groups: a.groups.clone() })
            .collect(),
        selected_arrangement: p.selected_arrangement.clone(),
        ccli_song_number: p.ccli_song_number,
        bible_reference: p.bible_reference.clone(),
        transition: tr(&p.transition),
    }
}

fn slide(s: &m::Slide) -> pb::Slide {
    use pb::action::Kind as A;
    use pb::element::Kind as E;
    pb::Slide {
        id: s.id.clone(),
        label: s.label.clone(),
        enabled: s.enabled,
        size: s.size.to_vec(),
        background: s.background.map(|c| c.to_vec()).unwrap_or_default(),
        elements: s
            .elements
            .iter()
            .map(|e| pb::Element {
                kind: Some(match e {
                    m::Element::Text(t) => E::Text(pb::TextBox {
                        name: t.name.clone(),
                        rect: t.rect.to_vec(),
                        text: t.text.clone(),
                        font: t.font.clone(),
                        size: t.size,
                        bold: t.bold,
                        italic: t.italic,
                        color: t.color.to_vec(),
                        all_caps: t.all_caps,
                        align: match t.align {
                            m::Align::Center => pb::Align::Center,
                            m::Align::Left => pb::Align::Left,
                            m::Align::Right => pb::Align::Right,
                            m::Align::Justified => pb::Align::Justified,
                        } as i32,
                        valign: match t.valign {
                            m::VAlign::Middle => pb::VAlign::Middle,
                            m::VAlign::Top => pb::VAlign::Top,
                            m::VAlign::Bottom => pb::VAlign::Bottom,
                        } as i32,
                        scale: match t.scale {
                            m::TextScale::ShrinkToFit => pb::TextScale::ShrinkToFit,
                            m::TextScale::Fixed => pb::TextScale::Fixed,
                            m::TextScale::GrowAndShrink => pb::TextScale::GrowAndShrink,
                        } as i32,
                        stroke: t.stroke.as_ref().map(|s| pb::Stroke { width: s.width, color: s.color.to_vec() }),
                        shadow: t.shadow.as_ref().map(|s| pb::Shadow {
                            color: s.color.to_vec(),
                            offset: s.offset.to_vec(),
                            blur: s.blur,
                        }),
                    }),
                    m::Element::Image { name, rect, path, opacity, .. } => {
                        E::Image(pb::Image { name: name.clone(), rect: rect.to_vec(), path: path.clone(), opacity: *opacity })
                    }
                    m::Element::Shape { name, rect, color } => {
                        E::Shape(pb::Shape { name: name.clone(), rect: rect.to_vec(), color: color.to_vec() })
                    }
                }),
            })
            .collect(),
        actions: s
            .actions
            .iter()
            .map(|a| pb::Action {
                kind: Some(match a {
                    m::Action::Media { path, foreground, looping } => {
                        A::Media(pb::MediaAction { path: path.clone(), foreground: *foreground, looping: *looping })
                    }
                    m::Action::AudienceLook { name } => A::AudienceLook(name.clone()),
                    m::Action::StageLayout { screen_id, name } => {
                        A::StageLayout(pb::StageLayoutAction { screen_id: screen_id.clone(), name: name.clone() })
                    }
                    m::Action::Timer { name } => A::Timer(name.clone()),
                    m::Action::Clear { target } => A::Clear(target.clone()),
                    m::Action::Prop { name } => A::Prop(name.clone()),
                    m::Action::Message { name } => A::Message(name.clone()),
                    m::Action::Other { kind } => A::Other(kind.clone()),
                }),
            })
            .collect(),
        notes: s.notes.clone(),
        transition: tr(&s.transition),
    }
}
