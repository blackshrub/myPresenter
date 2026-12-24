//! Cameras behind the lyrics: an NDI source on the network, or a camera or HDMI capture stick on this computer.
//! The settings name them, and the background `camera:<id>` shows one wherever a background can be chosen.
//!
//! One capture feeds every open view of a camera (the screens, the Next monitor, the editor), because a camera on
//! this computer opens only once. It runs while somebody looks and a little longer, so a song that comes back finds
//! it running. Pictures fill 1920x1080, newest first, like the speaker's laptop. A camera that stops leaves its last
//! picture, and the system health says so. One that never sent a picture holds nothing up: the lyrics are on air at
//! once, and after WAIT the background of the song shows (show.rs). The sound of a camera is never played.

use std::collections::HashMap;
use std::ffi::CString;
use std::sync::atomic::AtomicBool;
use std::sync::mpsc::{SyncSender, TrySendError, sync_channel};
use std::sync::{Arc, LazyLock, Mutex, MutexGuard, OnceLock, Weak};
use std::time::{Duration, Instant};

use ffmpeg_next as ff;
use renderer::ndi::{FOURCC_BGRA, FOURCC_BGRX, FOURCC_UYVY, Ndi};
use renderer::video::{Frame, Pixels, VideoSource};

pub use crate::laptop::SIZE;
pub use engine::model::{CAMERA, is_camera};

/// Without a first picture for this long, the background of the song shows in its place.
pub const WAIT: Duration = Duration::from_secs(4);
/// A camera that sent nothing for this long has no picture.
const SILENT: Duration = Duration::from_secs(2);
/// How long a capture runs on after its last view closed.
const GRACE: Duration = Duration::from_secs(10);
/// Between two tries to open a camera.
const RETRY: Duration = Duration::from_secs(2);
/// More than a church has, few enough for a list.
pub const MOST: usize = 12;

/// A camera the church named (settings.json).
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug, Default, PartialEq)]
#[serde(default)]
pub struct Camera {
    pub id: String,
    pub name: String,
    /// "ndi:<source name>" or "device:<name of the device>"
    pub source: String,
}

#[derive(Default)]
struct Input {
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    source: String,
    /// The open views, and whether each one still lives.
    views: Vec<(SyncSender<Frame>, Weak<AtomicBool>)>,
    last: Option<Frame>,
    seen: Option<Instant>,
    size: (u32, u32),
    counted: (u32, Option<Instant>),
    fps: f32,
    /// The capture that may deliver; an older one stops at its next picture.
    capture: Option<u64>,
    /// When the last view closed.
    alone: Option<Instant>,
}

#[derive(Default)]
struct Cameras {
    list: Vec<Camera>,
    inputs: HashMap<String, Arc<Input>>,
    captures: u64,
    /// Counts the changes of the list, so a view that was refused is tried again.
    version: u64,
}

static CAMERAS: LazyLock<Mutex<Cameras>> = LazyLock::new(Default::default);

fn cameras() -> MutexGuard<'static, Cameras> {
    CAMERAS.lock().unwrap_or_else(|e| e.into_inner())
}

fn id(path: &str) -> &str {
    path.strip_prefix(CAMERA).unwrap_or_default()
}

/// The id of a new camera follows from its source: a camera that is removed and added again is the same background
/// for the songs that use it.
pub fn new_id(source: &str, taken: &[api::pb::Camera]) -> String {
    use sha2::Digest;
    let id: String = sha2::Sha256::digest(source).iter().take(8).map(|b| format!("{b:02x}")).collect();
    if taken.iter().any(|c| c.id == id) { api::new_id() } else { id }
}

/// Takes the list of the settings. A camera with another source changes where it is on a screen now.
pub fn set(list: &[Camera]) {
    let mut all = cameras();
    if all.list == list { return; }
    all.version += 1;
    all.list = list.to_vec();
    all.inputs.retain(|id, input| {
        let source = list.iter().find(|c| c.id == *id).map(|c| c.source.as_str());
        let mut state = input.state();
        if source != Some(&state.source) { state.capture = None; }
        source.is_some()
    });
    let again: Vec<_> = all.inputs.iter().filter(|(_, input)| input.state().capture.is_none())
        .map(|(id, input)| (id.clone(), input.clone())).collect();
    for (id, input) in again {
        let source = list.iter().find(|c| c.id == id).map(|c| c.source.clone()).unwrap_or_default();
        let mut state = input.state();
        state.source = source;
        if state.used() { all.captures = start(&input, &mut state, all.captures); }
    }
}

pub fn list() -> Vec<Camera> {
    cameras().list.clone()
}

pub fn version() -> u64 {
    cameras().version
}

/// The name of the camera behind this background.
pub fn name(path: &str) -> Option<String> {
    cameras().list.iter().find(|c| c.id == id(path)).map(|c| c.name.clone())
}

/// A new view of the camera, with its last picture if it runs.
pub fn view(path: &str) -> Result<VideoSource, String> {
    let mut all = cameras();
    let camera = all.list.iter().find(|c| c.id == id(path)).cloned().ok_or("this camera is not in the settings")?;
    let input = all.inputs.entry(camera.id).or_insert_with(|| {
        Arc::new(Input { state: Mutex::new(State { source: camera.source, ..Default::default() }) })
    }).clone();
    let (tx, rx) = sync_channel(2);
    let view = VideoSource::live(rx, SIZE, format!("camera {}", camera.name));
    let mut state = input.state();
    if let Some(last) = state.last.as_ref().filter(|_| state.showing()) { let _ = tx.try_send(last.clone()); }
    state.views.push((tx, view.in_use()));
    state.alone = None;
    if state.capture.is_none() { all.captures = start(&input, &mut state, all.captures); }
    Ok(view)
}

/// Whether the camera sends pictures now, their size and their rate.
pub fn showing(id: &str) -> Option<((u32, u32), f32)> {
    let input = cameras().inputs.get(id).cloned()?;
    let state = input.state();
    state.showing().then_some((state.size, state.fps))
}

/// Cameras that a view waits for or shows, without a picture now: their names.
pub fn silent() -> Vec<String> {
    let all = cameras();
    all.list.iter().filter(|c| all.inputs.get(&c.id).is_some_and(|input| {
        let mut state = input.state();
        state.used() && state.capture.is_some() && !state.showing()
            && state.seen.or(state.counted.1).is_some_and(|t| t.elapsed() >= WAIT)
    })).map(|c| c.name.clone()).collect()
}

/// Waits up to `wait` for a picture of the camera (the check of a rundown).
pub fn answers(path: &str, wait: Duration, cancelled: &dyn Fn() -> bool) -> bool {
    let Ok(_view) = view(path) else { return false };
    let start = Instant::now();
    while start.elapsed() < wait && !cancelled() {
        if showing(id(path)).is_some() { return true; }
        std::thread::sleep(Duration::from_millis(50));
    }
    showing(id(path)).is_some()
}

/// Stops every capture before the process ends: NDI and FFmpeg must not be inside a call then.
pub fn close() {
    let inputs: Vec<_> = cameras().inputs.drain().map(|(_, input)| input).collect();
    for input in &inputs { input.state().capture = None; }
    let start = Instant::now();
    while inputs.iter().any(|input| Arc::strong_count(input) > 1) && start.elapsed() < Duration::from_millis(600) {
        std::thread::sleep(Duration::from_millis(10));
    }
}

impl State {
    fn showing(&self) -> bool {
        self.seen.is_some_and(|t| t.elapsed() < SILENT)
    }

    fn used(&mut self) -> bool {
        self.views.retain(|(_, alive)| alive.strong_count() > 0);
        !self.views.is_empty()
    }
}

/// Starts a capture and returns its number. `state` is the locked state of `input`.
fn start(input: &Arc<Input>, state: &mut State, last: u64) -> u64 {
    let id = last + 1;
    (state.capture, state.counted) = (Some(id), (0, Some(Instant::now())));
    let (source, input) = (state.source.clone(), input.clone());
    let _ = std::thread::Builder::new().name("camera".into()).spawn(move || {
        let mut said = String::new(); // once for each reason: a camera may stay off for a whole service
        while input.wanted(id) {
            let result = match source.split_once(':') {
                Some(("ndi", name)) => ndi(name, &input, id),
                Some(("device", name)) => device(name, &input, id),
                _ => Err("unknown source".into()),
            };
            if let Err(e) = result && e != said { eprintln!("camera {source}: {e}"); said = e; }
            let ended = Instant::now();
            while ended.elapsed() < RETRY && input.wanted(id) { std::thread::sleep(Duration::from_millis(100)); }
        }
    });
    id
}

impl Input {
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Whether capture `id` goes on. It ends itself when nobody has looked for GRACE.
    fn wanted(&self, id: u64) -> bool {
        let mut state = self.state();
        if state.capture != Some(id) { return false; }
        if state.used() {
            state.alone = None;
        } else if state.alone.get_or_insert_with(Instant::now).elapsed() >= GRACE {
            (state.capture, state.last) = (None, None);
            return false;
        }
        true
    }

    /// Hands a picture to every view. A view that is busy drawing misses it.
    fn show(&self, id: u64, size: (u32, u32), frame: Frame) {
        let mut state = self.state();
        if state.capture != Some(id) { return; }
        let now = Instant::now();
        (state.seen, state.size) = (Some(now), size);
        state.counted.0 += 1;
        let since = state.counted.1.map_or(0., |t| (now - t).as_secs_f32());
        if since >= 1. {
            state.fps = state.counted.0 as f32 / since;
            state.counted = (0, Some(now));
        }
        state.views.retain(|(tx, _)| !matches!(tx.try_send(frame.clone()), Err(TrySendError::Disconnected(_))));
        state.last = Some(frame);
    }
}

fn library() -> Result<&'static Ndi, String> {
    static NDI: OnceLock<Result<Ndi, String>> = OnceLock::new();
    NDI.get_or_init(Ndi::load).as_ref().map_err(Clone::clone)
}

fn ndi(name: &str, input: &Input, id: u64) -> Result<(), String> {
    let mut fill = Fill::default();
    library()?.watch(name, |picture| {
        if let Some(p) = picture {
            let size = (p.width, p.height);
            let format = match p.fourcc {
                FOURCC_UYVY => ff::format::Pixel::UYVY422,
                FOURCC_BGRA | FOURCC_BGRX => ff::format::Pixel::BGRA,
                _ => return input.wanted(id),
            };
            // NDI: BT.709 from 720 lines on, BT.601 below.
            let colour = Colour { bt601: p.height < 720, full_range: false };
            let mut planes = [std::ptr::null(); 8];
            let mut strides = [0; 8];
            (planes[0], strides[0]) = (p.data.as_ptr(), p.stride as i32);
            if let Some(frame) = fill.picture(format, size, &planes, &strides, colour) { input.show(id, size, frame); }
        }
        input.wanted(id)
    })
}

/// The part of FFmpeg that knows the cameras of this system.
const SYSTEM: &str = if cfg!(windows) { "dshow" } else if cfg!(target_os = "macos") { "avfoundation" } else { "v4l2" };

fn system(name: &str) -> Result<*const ff::ffi::AVInputFormat, String> {
    static REGISTERED: OnceLock<()> = OnceLock::new();
    REGISTERED.get_or_init(ff::device::register_all);
    let name = CString::new(name).unwrap_or_default();
    // SAFETY: a lookup by name in FFmpeg's fixed list.
    let format = unsafe { ff::ffi::av_find_input_format(name.as_ptr()) };
    if format.is_null() { Err("this copy of FFmpeg cannot open cameras".into()) } else { Ok(format) }
}

/// Opens a camera of this computer with the best of these modes that it has.
fn open(system_name: &str, url: &str) -> Result<ff::format::context::Input, String> {
    let format = system(system_name)?;
    let url = CString::new(url).map_err(|_| "invalid camera name")?;
    let mut said = String::new();
    for mode in [Some(("1920x1080", "30")), Some(("1280x720", "30")), Some(("1920x1080", "25")), Some(("1280x720", "25")), None] {
        let mut options = ff::Dictionary::new();
        if system_name != "lavfi" {
            if let Some((size, rate)) = mode { options.set("video_size", size); options.set("framerate", rate); }
            if system_name == "dshow" { options.set("rtbufsize", "64M"); }
            if system_name == "avfoundation" { options.set("pixel_format", "uyvy422"); }
        }
        options.set("fflags", "nobuffer");
        // SAFETY: FFmpeg owns the context until open succeeds; `wrap` frees it.
        unsafe {
            let (mut context, mut options) = (std::ptr::null_mut(), options.disown());
            let code = ff::ffi::avformat_open_input(&mut context, url.as_ptr(), format, &mut options);
            ff::ffi::av_dict_free(&mut options);
            if code >= 0 { return Ok(ff::format::context::Input::wrap(context)); }
            said = ff::Error::from(code).to_string();
        }
        if system_name == "lavfi" { break; }
    }
    Err(said)
}

fn device(name: &str, input: &Input, id: u64) -> Result<(), String> {
    // "lavfi" draws a test picture: a computer without a camera can still test the whole path.
    let (system, url) = match name.strip_prefix("lavfi:") {
        Some(graph) => ("lavfi", graph.to_owned()),
        None if cfg!(windows) => (SYSTEM, format!("video={name}")),
        None if cfg!(target_os = "macos") => (SYSTEM, format!("{name}:none")),
        None => (SYSTEM, name.to_owned()),
    };
    let mut camera = open(system, &url)?;
    let error = |e: ff::Error| e.to_string();
    let stream = camera.streams().best(ff::media::Type::Video).ok_or("no picture")?;
    let index = stream.index();
    let mut context = ff::codec::context::Context::from_parameters(stream.parameters()).map_err(error)?;
    context.set_flags(ff::codec::Flags::LOW_DELAY);
    context.set_threading(ff::codec::threading::Config { kind: ff::codec::threading::Type::Slice, count: 4, ..Default::default() });
    let mut decoder = context.decoder().video().map_err(error)?;
    let mut decoded = ff::frame::Video::empty();
    let mut fill = Fill::default();
    let mut packet = ff::Packet::empty();
    while input.wanted(id) {
        match packet.read(&mut camera) {
            Ok(()) => {}
            Err(ff::Error::Other { errno }) if errno == ff::error::EAGAIN => {
                std::thread::sleep(Duration::from_millis(2));
                continue;
            }
            Err(e) => return Err(error(e)), // unplugged
        }
        if packet.stream() != index || decoder.send_packet(&packet).is_err() { continue; }
        while decoder.receive_frame(&mut decoded).is_ok() {
            let size = (decoded.width(), decoded.height());
            let tagged = decoded.color_space();
            let motion = decoder.id() == ff::codec::Id::MJPEG; // JPEG is BT.601 by definition
            let colour = Colour {
                bt601: match tagged {
                    ff::color::Space::BT709 => false,
                    ff::color::Space::Unspecified => motion || size.1 < 720,
                    _ => true,
                },
                full_range: decoded.color_range() == ff::color::Range::JPEG,
            };
            // SAFETY: the planes stay valid while `decoded` holds the frame.
            let (planes, strides) = unsafe {
                let f = &*decoded.as_ptr();
                (f.data.map(|p| p.cast_const()), f.linesize)
            };
            if let Some(frame) = fill.picture(decoded.format(), size, &planes, &strides, colour) { input.show(id, size, frame); }
        }
    }
    Ok(())
}

/// A camera or an NDI source that can be chosen now: (source, name as people see it).
pub type Found = (String, String);

/// The cameras of this computer.
pub fn devices() -> Vec<Found> {
    #[cfg(target_os = "macos")]
    return mac_devices();
    #[cfg(not(target_os = "macos"))]
    {
        let Ok(format) = system(SYSTEM) else { return Vec::new() };
        let mut found = Vec::new();
        // SAFETY: the list belongs to us until it is freed, and its names are C strings.
        unsafe {
            let mut list = std::ptr::null_mut();
            if ff::ffi::avdevice_list_input_sources(format, std::ptr::null(), std::ptr::null_mut(), &mut list) >= 0 && !list.is_null() {
                for i in 0..(*list).nb_devices.max(0) as usize {
                    let device = &**(*list).devices.add(i);
                    let kinds = std::slice::from_raw_parts(device.media_types, if device.media_types.is_null() { 0 } else { device.nb_media_types.max(0) as usize });
                    if !kinds.is_empty() && !kinds.contains(&ff::ffi::AVMediaType::AVMEDIA_TYPE_VIDEO) { continue; }
                    let text = |p| std::ffi::CStr::from_ptr(p).to_string_lossy().into_owned();
                    let (name, label) = (text(device.device_name), text(device.device_description));
                    found.push((format!("device:{name}"), label));
                }
            }
            ff::ffi::avdevice_free_list_devices(&mut list);
        }
        found
    }
}

#[cfg(target_os = "macos")]
fn mac_devices() -> Vec<Found> {
    use objc2::{class, msg_send, rc::Retained, runtime::NSObject};
    use objc2_foundation::NSString;
    let _ = system(SYSTEM); // loads AVFoundation
    // SAFETY: documented AVCaptureDevice class and instance methods; "vide" is AVMediaTypeVideo.
    unsafe {
        let kind = NSString::from_str("vide");
        let devices: Option<Retained<NSObject>> = msg_send![class!(AVCaptureDevice), devicesWithMediaType: &*kind];
        let Some(devices) = devices else { return Vec::new() };
        let count: usize = msg_send![&*devices, count];
        (0..count).filter_map(|i| {
            let device: Option<Retained<NSObject>> = msg_send![&*devices, objectAtIndex: i];
            let name: Option<Retained<NSString>> = msg_send![&*device?, localizedName];
            name.map(|n| (format!("device:{n}"), n.to_string()))
        }).collect()
    }
}

/// The NDI sources on the network, without the outputs of myPresenter itself. The first call after a while returns
/// few: NDI needs a moment to find them, so a window that shows them asks again.
pub fn sources() -> Result<Vec<Found>, String> {
    static FINDER: Mutex<Option<usize>> = Mutex::new(None);
    let ndi = library()?;
    let mut finder = FINDER.lock().unwrap_or_else(|e| e.into_inner());
    let mut found: Vec<Found> = ndi.sources(&mut finder, 300).into_iter()
        .filter(|name| !name.contains("(myPresenter "))
        .map(|name| (format!("ndi:{name}"), name)).collect();
    found.sort();
    Ok(found)
}

/// Everything that can be chosen now, and how the cameras of the settings do.
pub fn find() -> api::pb::CameraList {
    let sources = sources();
    let choice = |ndi| move |(source, name)| api::pb::FoundCamera { source, name, ndi };
    api::pb::CameraList {
        ndi_available: sources.is_ok(),
        found: devices().into_iter().map(choice(false)).chain(sources.unwrap_or_default().into_iter().map(choice(true))).collect(),
        states: list().into_iter().filter_map(|c| showing(&c.id).map(|((width, height), fps)| api::pb::CameraState {
            id: c.id, width, height, fps: fps.into(),
        })).collect(),
    }
}

#[derive(Clone, Copy)]
struct Colour {
    bt601: bool,
    full_range: bool,
}

/// Scales a picture until it fills 1920x1080 and cuts off what is outside, as any background does.
#[derive(Default)]
struct Fill {
    scaler: Option<((ff::format::Pixel, u32, u32), ff::software::scaling::Context, (usize, usize))>,
}

impl Fill {
    fn picture(&mut self, format: ff::format::Pixel, (w, h): (u32, u32), planes: &[*const u8; 8], strides: &[i32; 8], colour: Colour) -> Option<Frame> {
        if w < 2 || h < 2 { return None; }
        let key = (format, w, h);
        if self.scaler.as_ref().is_none_or(|s| s.0 != key) {
            let (cw, ch) = covering((w, h));
            let context = ff::software::scaling::Context::get(
                format, w, h, ff::format::Pixel::NV12, cw, ch, ff::software::scaling::Flags::BILINEAR,
            ).map_err(|e| eprintln!("camera scaler: {e}")).ok()?;
            self.scaler = Some((key, context, (cw as usize, ch as usize)));
        }
        let (_, context, (cw, ch)) = self.scaler.as_mut()?;
        let (cw, ch) = (*cw, *ch);
        let stride = cw.next_multiple_of(64);
        let (width, height) = (SIZE.0 as usize, SIZE.1 as usize);
        let (mut y, mut uv) = (vec![0u8; stride * ch], vec![0u8; stride * ch / 2]);
        let to = [y.as_mut_ptr(), uv.as_mut_ptr(), std::ptr::null_mut(), std::ptr::null_mut()];
        // SAFETY: the source planes hold `h` rows of their strides, and both target planes fit `ch` rows.
        let rows = unsafe {
            ff::ffi::sws_scale(context.as_mut_ptr(), planes.as_ptr(), strides.as_ptr(), 0, h as i32,
                to.as_ptr(), [stride as i32, stride as i32, 0, 0].as_ptr())
        };
        if rows <= 0 { return None; }
        if (stride, ch) != (width, height) {
            let (x0, y0) = (((cw - width) / 2) & !1, ((ch - height) / 2) & !1);
            let cut = |plane: &[u8], y0: usize, rows: usize| {
                let mut out = Vec::with_capacity(width * rows);
                for row in 0..rows { out.extend_from_slice(&plane[(y0 + row) * stride + x0..][..width]); }
                out
            };
            (y, uv) = (cut(&y, y0, height), cut(&uv, y0 / 2, height / 2));
        }
        // swscale makes limited NV12 of RGB and of the YUVJ formats, and with the BT.601 matrix from RGB.
        use ff::format::Pixel::{BGRA, YUVJ420P, YUVJ422P, YUVJ444P};
        let bt601 = colour.bt601 || format == BGRA;
        let full_range = colour.full_range && !matches!(format, YUVJ420P | YUVJ422P | YUVJ444P);
        Some(Frame { width: SIZE.0, height: SIZE.1, pixels: Pixels::Nv12 { y, uv }, time: 0., bt601, full_range })
    }
}

/// The smallest even-sized picture of this shape that covers SIZE.
fn covering((w, h): (u32, u32)) -> (u32, u32) {
    let (bw, bh) = (u64::from(SIZE.0), u64::from(SIZE.1));
    let (w, h) = (u64::from(w), u64::from(h));
    let (cw, ch) = if w * bh >= h * bw { ((w * bh).div_ceil(h), bh) } else { (bw, (h * bw).div_ceil(w)) };
    (cw.next_multiple_of(2) as u32, ch.next_multiple_of(2) as u32)
}

/// Tests that set the cameras take turns: the list belongs to the whole process.
#[cfg(test)]
pub(crate) static TURN: Mutex<()> = Mutex::new(());

#[cfg(test)]
mod tests {
    use super::*;

    fn camera(id: &str, source: &str) -> Camera {
        Camera { id: id.into(), name: format!("Camera {id}"), source: source.into() }
    }

    fn picture(view: &mut VideoSource, wait: Duration) -> Option<Frame> {
        let start = Instant::now();
        while start.elapsed() < wait {
            if let Some(frame) = view.frame_at(0.) { return Some(frame.clone()); }
            std::thread::sleep(Duration::from_millis(5));
        }
        None
    }

    #[test]
    fn a_picture_covers_the_screen_in_its_own_shape() {
        assert_eq!(covering((1920, 1080)), (1920, 1080));
        assert_eq!(covering((1280, 720)), (1920, 1080));
        assert_eq!(covering((3840, 2160)), (1920, 1080));
        assert_eq!(covering((640, 480)), (1920, 1440));
        assert_eq!(covering((1080, 1920)), (1920, 3414));
        assert_eq!(covering((2560, 1080)), (2560, 1080));
        // The middle of a 4:3 picture: its top and bottom are cut off.
        let (w, h) = (640usize, 480usize);
        let rgb: Vec<u8> = (0..h).flat_map(|y| [if (60..420).contains(&y) { 255u8 } else { 0 }; 4].repeat(w)).collect();
        let (mut planes, mut strides) = ([std::ptr::null(); 8], [0; 8]);
        (planes[0], strides[0]) = (rgb.as_ptr(), w as i32 * 4);
        let frame = Fill::default().picture(ff::format::Pixel::BGRA, (640, 480), &planes, &strides, Colour { bt601: false, full_range: false }).unwrap();
        let Pixels::Nv12 { y, uv } = &frame.pixels else { panic!() };
        assert_eq!((y.len(), uv.len(), frame.bt601), (1920 * 1080, 1920 * 540, true));
        assert!(y[1920 * 8..1920 * 1072].iter().all(|v| *v >= 230), "white from the top to the bottom");
    }

    /// The whole path from FFmpeg's device layer to two views, with the test picture in place of a camera.
    #[test]
    fn one_capture_feeds_every_view_and_follows_the_settings() {
        let _turn = TURN.lock().unwrap_or_else(|e| e.into_inner());
        let test = |size: &str| format!("device:lavfi:testsrc2=size={size}:rate=30,realtime");
        set(&[camera("front", &test("1280x720")), camera("off", "device:lavfi:nothing-like-this")]);
        assert!(view("camera:gone").is_err());
        assert_eq!(name("camera:front").as_deref(), Some("Camera front"));
        let mut screens = view("camera:front").unwrap();
        assert!(picture(&mut screens, Duration::from_secs(5)).is_some());
        let mut next = view("camera:front").unwrap();
        assert!(picture(&mut next, Duration::from_millis(300)).is_some(), "a later view has the last picture at once");
        assert_eq!(showing("front").unwrap().0, (1280, 720));
        let seen = cameras().captures;
        assert_eq!(seen, 1, "one capture for both");

        // Another source in the settings: the open views go on with it.
        set(&[camera("front", &test("640x360")), camera("off", "device:lavfi:nothing-like-this")]);
        let start = Instant::now();
        while showing("front").is_none_or(|s| s.0 != (640, 360)) {
            assert!(start.elapsed() < Duration::from_secs(5));
            std::thread::sleep(Duration::from_millis(20));
        }
        while screens.frame_at(0.).is_some() {}
        assert!(picture(&mut screens, Duration::from_secs(1)).is_some());

        assert!(answers("camera:front", Duration::from_secs(2), &|| false));
        assert!(!answers("camera:off", Duration::from_millis(400), &|| false));
        drop((screens, next));
        assert!(!cameras().inputs["front"].state().used());
        close();
        assert!(cameras().inputs.is_empty());
        set(&[]);
        assert!(view("camera:front").is_err());
    }

    /// A real NDI sender that starts after the view, stops, and comes back.
    #[test]
    #[ignore = "needs the NDI library, and NDI_CONFIG_DIR with networks.ips 127.0.0.1"]
    fn an_ndi_source_shows_when_it_starts_and_again_when_it_returns() {
        let host = std::fs::read_to_string("/proc/sys/kernel/hostname").unwrap().trim().to_uppercase();
        let name = format!("Test camera {}", std::process::id());
        set(&[camera("ndi", &format!("ndi:{host} ({name})"))]);
        let mut hall = view("camera:ndi").unwrap();
        assert!(picture(&mut hall, Duration::from_millis(600)).is_none(), "nothing sends yet");
        let rgba = [200u8, 30, 30, 255].repeat(1280 * 720);
        for turn in 0..2 {
            let sender = library().unwrap().sender(&name, false).unwrap();
            let start = Instant::now();
            while showing("ndi").is_none() {
                assert!(start.elapsed() < Duration::from_secs(12), "turn {turn}: no picture");
                sender.send(&rgba, 1280, 720, (30, 1));
                std::thread::sleep(Duration::from_millis(33));
            }
            println!("turn {turn}: a picture after {} ms", start.elapsed().as_millis());
            assert_eq!(showing("ndi").unwrap().0, (1280, 720));
            let frame = picture(&mut hall, Duration::from_secs(1)).expect("the view shows it");
            let Pixels::Nv12 { y, .. } = &frame.pixels else { panic!() };
            assert!((60..110).contains(&y[1920 * 540 + 960]), "red, not black: {}", y[1920 * 540 + 960]);
            drop(sender);
            std::thread::sleep(SILENT + Duration::from_millis(500));
            assert!(showing("ndi").is_none(), "the camera is gone");
            while hall.frame_at(0.).is_some() {}
        }
        drop(hall);
        close();
        set(&[]);
    }
}
