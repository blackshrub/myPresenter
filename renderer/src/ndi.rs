//! Minimal NDI binding over the runtime library NDI Tools installs (NDI_RUNTIME_DIR_V6 on Windows),
//! loaded at run time so building needs no SDK. Layouts follow Processing.NDI.Lib.h of NDI 6.

use libloading::{Library, Symbol};
use std::ffi::{CStr, CString, c_char, c_int, c_void};

const fn fourcc(s: &[u8; 4]) -> u32 {
    (s[0] as u32) | (s[1] as u32) << 8 | (s[2] as u32) << 16 | (s[3] as u32) << 24
}
pub const FOURCC_RGBA: u32 = fourcc(b"RGBA");
pub const FOURCC_UYVY: u32 = fourcc(b"UYVY");
pub const FOURCC_UYVA: u32 = fourcc(b"UYVA");
pub const FOURCC_BGRA: u32 = fourcc(b"BGRA");
pub const FOURCC_BGRX: u32 = fourcc(b"BGRX");
/// Planar 32-bit float audio, the only audio format NDI 6 sends.
const FOURCC_FLTP: u32 = fourcc(b"FLTp");
const PROGRESSIVE: c_int = 1;
const TIMECODE_SYNTHESIZE: i64 = i64::MAX;
const RECV_COLOR_UYVY_BGRA: c_int = 1;
const RECV_COLOR_RGBX_RGBA: c_int = 2;
const RECV_BANDWIDTH_HIGHEST: c_int = 100;
const FRAME_TYPE_VIDEO: c_int = 1;
const FRAME_TYPE_AUDIO: c_int = 2;

#[repr(C)]
struct VideoFrame {
    xres: c_int,
    yres: c_int,
    fourcc: u32,
    frame_rate_n: c_int,
    frame_rate_d: c_int,
    picture_aspect_ratio: f32,
    frame_format_type: c_int,
    timecode: i64,
    data: *mut u8,
    line_stride: c_int,
    metadata: *const c_char,
    timestamp: i64,
}

#[repr(C)]
struct AudioFrame {
    sample_rate: c_int,
    no_channels: c_int,
    no_samples: c_int,
    timecode: i64,
    fourcc: u32,
    data: *mut u8,
    channel_stride_in_bytes: c_int,
    metadata: *const c_char,
    timestamp: i64,
}

#[repr(C)]
struct SendCreate {
    name: *const c_char,
    groups: *const c_char,
    clock_video: bool,
    clock_audio: bool,
}

#[repr(C)]
struct FindCreate {
    show_local_sources: bool,
    groups: *const c_char,
    extra_ips: *const c_char,
}

#[repr(C)]
#[derive(Clone, Copy)]
struct Source {
    name: *const c_char,
    url: *const c_char,
}

#[repr(C)]
struct RecvCreate {
    source: Source,
    color_format: c_int,
    bandwidth: c_int,
    allow_video_fields: bool,
    recv_name: *const c_char,
}

type Handle = *mut c_void;

pub struct Ndi {
    // shortcut: the library stays mapped until the process exits, because NDI's worker threads can
    // outlive NDIlib_destroy and unloading under them crashes; fine for a long-running app.
    lib: std::mem::ManuallyDrop<Library>,
}

impl Ndi {
    pub fn load() -> Result<Self, String> {
        // Windows: the copy installed beside the program (NDI's advice for applications), else the NDI 6 runtime
        let beside = std::env::current_exe()
            .ok()
            .and_then(|e| Some(e.parent()?.join("Processing.NDI.Lib.x64.dll")))
            .filter(|p| cfg!(windows) && p.is_file());
        let path = if let Some(p) = beside {
            p.display().to_string()
        } else if cfg!(windows) {
            let dir = std::env::var("NDI_RUNTIME_DIR_V6")
                .map_err(|_| "NDI 6 runtime not installed (NDI_RUNTIME_DIR_V6 unset)")?;
            format!("{dir}\\Processing.NDI.Lib.x64.dll")
        } else if cfg!(target_os = "macos") {
            let bundled = std::env::current_exe().ok()
                .and_then(|e| Some(e.parent()?.parent()?.join("Frameworks/libndi.dylib")));
            bundled.into_iter()
                .chain(std::env::var_os("NDI_RUNTIME_DIR_V6").map(|s| std::path::PathBuf::from(s).join("libndi.dylib")))
                .chain([std::path::PathBuf::from("/usr/local/lib/libndi.dylib")])
                .find(|p| p.is_file())
                .ok_or("NDI runtime for macOS is unavailable")?
                .display().to_string()
        } else {
            "libndi.so.6".to_owned()
        };
        // SAFETY: loading the vendor library runs its initialisers, nothing else.
        let lib = unsafe { Library::new(&path) }.map_err(|e| format!("load {path}: {e}"))?;
        // Reject an incomplete runtime before a worker or the Drop impl
        // can use it. Keep a good library mapped for all later calls.
        for name in [
            "NDIlib_initialize", "NDIlib_destroy",
            "NDIlib_send_create", "NDIlib_send_destroy", "NDIlib_send_get_tally",
            "NDIlib_send_get_no_connections", "NDIlib_send_send_video_v2", "NDIlib_send_send_audio_v3",
            "NDIlib_find_create_v2", "NDIlib_find_destroy", "NDIlib_find_wait_for_sources",
            "NDIlib_find_get_current_sources", "NDIlib_recv_create_v3", "NDIlib_recv_destroy",
            "NDIlib_recv_capture_v3", "NDIlib_recv_set_tally", "NDIlib_recv_free_video_v2",
            "NDIlib_recv_free_audio_v3",
        ] {
            // SAFETY: check only that the symbol exists, without invoking it.
            unsafe { lib.get::<*const c_void>(name.as_bytes()) }
                .map_err(|_| format!("NDI 6 runtime missing {name}"))?;
        }
        let ndi = Self {
            lib: std::mem::ManuallyDrop::new(lib),
        };
        if !unsafe { (ndi.sym::<unsafe extern "C" fn() -> bool>(b"NDIlib_initialize\0"))() } {
            return Err("NDIlib_initialize failed: CPU not supported".into());
        }
        Ok(ndi)
    }

    fn sym<T>(&self, name: &[u8]) -> Symbol<'_, T> {
        unsafe { self.lib.get(name) }
            .unwrap_or_else(|e| panic!("NDI symbol {}: {e}", String::from_utf8_lossy(name)))
    }

    /// `clock_video` paces send() to the frame rate, as a real output does.
    pub fn sender(&self, name: &str, clock_video: bool) -> Result<Sender<'_>, &'static str> {
        let name = CString::new(name).map_err(|_| "invalid NDI source name")?;
        let settings = SendCreate {
            name: name.as_ptr(),
            groups: std::ptr::null(),
            clock_video,
            clock_audio: false,
        };
        let handle = unsafe {
            (self.sym::<unsafe extern "C" fn(*const SendCreate) -> Handle>(b"NDIlib_send_create\0"))(
                &settings,
            )
        };
        if handle.is_null() {
            return Err("NDIlib_send_create failed");
        }
        Ok(Sender {
            ndi: self,
            handle,
            _name: name,
        })
    }

    /// The sources on the network now, waiting up to `wait_ms` for a change first (a finder kept
    /// between calls: discovery takes a moment).
    pub fn sources(&self, finder: &mut Option<usize>, wait_ms: u32) -> Vec<String> {
        let handle = *finder.get_or_insert_with(|| {
            let settings = FindCreate {
                show_local_sources: true,
                groups: std::ptr::null(),
                extra_ips: std::ptr::null(),
            };
            let h = unsafe {
                (self.sym::<unsafe extern "C" fn(*const FindCreate) -> Handle>(
                    b"NDIlib_find_create_v2\0",
                ))(&settings)
            };
            h as usize
        }) as Handle;
        if handle.is_null() {
            *finder = None;
            return Vec::new();
        }
        unsafe {
            (self.sym::<unsafe extern "C" fn(Handle, u32) -> bool>(b"NDIlib_find_wait_for_sources\0"))(
                handle, wait_ms,
            )
        };
        let mut n = 0u32;
        let list = unsafe {
            (self.sym::<unsafe extern "C" fn(Handle, *mut u32) -> *const Source>(
                b"NDIlib_find_get_current_sources\0",
            ))(handle, &mut n)
        };
        if list.is_null() {
            return Vec::new();
        }
        (0..n as usize)
            .filter(|&i| !unsafe { (*list.add(i)).name }.is_null())
            .map(|i| unsafe { CStr::from_ptr((*list.add(i)).name) }.to_string_lossy().into_owned())
            .collect()
    }

    /// Finds a source whose name contains `needle`, connects, and returns its first video frame
    /// as (width, height, fourcc, tightly packed pixels).
    pub fn receive_one(
        &self,
        needle: &str,
        timeout_ms: u32,
    ) -> Result<(u32, u32, u32, Vec<u8>), String> {
        let mut first = None;
        self.receive(needle, timeout_ms, |frame| {
            if let Received::Video {
                width,
                height,
                fourcc,
                pixels,
                ..
            } = frame
            {
                first = Some((width, height, fourcc, pixels));
                return false;
            }
            true
        })?;
        first.ok_or_else(|| "no video frame before the timeout".to_owned())
    }

    /// Finds a source whose name contains `needle`, connects (video as RGBA), and hands every frame
    /// to `on_frame` until it returns false or `timeout_ms` has passed.
    pub fn receive(
        &self,
        needle: &str,
        timeout_ms: u32,
        on_frame: impl FnMut(Received) -> bool,
    ) -> Result<(), String> {
        self.receive_tallied(needle, timeout_ms, false, on_frame)
    }

    /// [`Ndi::receive`], telling the source it is on this receiver's program bus when `program` is
    /// set, as vMix does for the input on air (the test for [`Sender::tally`]).
    pub fn receive_tallied(
        &self,
        needle: &str,
        timeout_ms: u32,
        program: bool,
        mut on_frame: impl FnMut(Received) -> bool,
    ) -> Result<(), String> {
        let find_settings = FindCreate {
            show_local_sources: true,
            groups: std::ptr::null(),
            extra_ips: std::ptr::null(),
        };
        let finder = unsafe {
            (self.sym::<unsafe extern "C" fn(*const FindCreate) -> Handle>(
                b"NDIlib_find_create_v2\0",
            ))(&find_settings)
        };
        if finder.is_null() {
            return Err("NDIlib_find_create_v2 failed".into());
        }
        let wait = self
            .sym::<unsafe extern "C" fn(Handle, u32) -> bool>(b"NDIlib_find_wait_for_sources\0");
        let current = self.sym::<unsafe extern "C" fn(Handle, *mut u32) -> *const Source>(
            b"NDIlib_find_get_current_sources\0",
        );
        let deadline =
            std::time::Instant::now() + std::time::Duration::from_millis(timeout_ms as u64);
        let mut found = None;
        let mut seen = Vec::new();
        while found.is_none() && std::time::Instant::now() < deadline {
            unsafe { wait(finder, 1000) };
            let mut n = 0u32;
            let list = unsafe { current(finder, &mut n) };
            seen.clear();
            if list.is_null() {
                continue;
            }
            for i in 0..n as usize {
                let s = unsafe { *list.add(i) };
                if s.name.is_null() {
                    continue;
                }
                let name = unsafe { CStr::from_ptr(s.name) }
                    .to_string_lossy()
                    .into_owned();
                if name.contains(needle) {
                    found = Some(s);
                }
                seen.push(name);
            }
        }
        let Some(source) = found else {
            unsafe { (self.sym::<unsafe extern "C" fn(Handle)>(b"NDIlib_find_destroy\0"))(finder) };
            return Err(format!(
                "no NDI source containing {needle:?}; seen {seen:?}"
            ));
        };
        let recv_settings = RecvCreate {
            source,
            color_format: RECV_COLOR_RGBX_RGBA,
            bandwidth: RECV_BANDWIDTH_HIGHEST,
            allow_video_fields: false,
            recv_name: std::ptr::null(),
        };
        let recv = unsafe {
            (self.sym::<unsafe extern "C" fn(*const RecvCreate) -> Handle>(
                b"NDIlib_recv_create_v3\0",
            ))(&recv_settings)
        };
        // the source list (and its strings) must outlive recv_create, so destroy the finder only now
        unsafe { (self.sym::<unsafe extern "C" fn(Handle)>(b"NDIlib_find_destroy\0"))(finder) };
        if recv.is_null() {
            return Err("NDIlib_recv_create_v3 failed".into());
        }
        if program {
            let tally = TallyRaw {
                on_program: true,
                on_preview: false,
            };
            unsafe {
                (self.sym::<unsafe extern "C" fn(Handle, *const TallyRaw) -> bool>(
                    b"NDIlib_recv_set_tally\0",
                ))(recv, &tally)
            };
        }
        let capture = self.sym::<unsafe extern "C" fn(
            Handle,
            *mut VideoFrame,
            *mut AudioFrame,
            *mut c_void,
            u32,
        ) -> c_int>(b"NDIlib_recv_capture_v3\0");
        let free_video = self
            .sym::<unsafe extern "C" fn(Handle, *const VideoFrame)>(b"NDIlib_recv_free_video_v2\0");
        let free_audio = self
            .sym::<unsafe extern "C" fn(Handle, *const AudioFrame)>(b"NDIlib_recv_free_audio_v3\0");
        while std::time::Instant::now() < deadline {
            let mut video: VideoFrame = unsafe { std::mem::zeroed() };
            let mut audio: AudioFrame = unsafe { std::mem::zeroed() };
            let kind = unsafe { capture(recv, &mut video, &mut audio, std::ptr::null_mut(), 1000) };
            let frame = match kind {
                FRAME_TYPE_VIDEO => {
                    let (w, h, stride) = (
                        video.xres as usize,
                        video.yres as usize,
                        video.line_stride as usize,
                    );
                    let mut px = Vec::with_capacity(w * h * 4);
                    for y in 0..h {
                        let row = unsafe {
                            std::slice::from_raw_parts(video.data.add(y * stride), w * 4)
                        };
                        px.extend_from_slice(row);
                    }
                    unsafe { free_video(recv, &video) };
                    Received::Video {
                        timecode: video.timecode,
                        rate: (video.frame_rate_n, video.frame_rate_d),
                        width: w as u32,
                        height: h as u32,
                        fourcc: video.fourcc,
                        pixels: px,
                    }
                }
                FRAME_TYPE_AUDIO => {
                    let (channels, samples) =
                        (audio.no_channels as usize, audio.no_samples as usize);
                    let stride = audio.channel_stride_in_bytes as usize / 4;
                    let mut planar = Vec::with_capacity(channels * samples);
                    for c in 0..channels {
                        let ch = unsafe {
                            std::slice::from_raw_parts(
                                (audio.data as *const f32).add(c * stride),
                                samples,
                            )
                        };
                        planar.extend_from_slice(ch);
                    }
                    unsafe { free_audio(recv, &audio) };
                    Received::Audio {
                        timecode: audio.timecode,
                        sample_rate: audio.sample_rate as u32,
                        channels,
                        samples,
                        planar,
                    }
                }
                _ => continue,
            };
            if !on_frame(frame) {
                break;
            }
        }
        unsafe { (self.sym::<unsafe extern "C" fn(Handle)>(b"NDIlib_recv_destroy\0"))(recv) };
        Ok(())
    }

    /// Receives the pictures of the source with exactly this name until `on_picture` returns false. It is asked at
    /// least five times a second, with None while no picture comes. NDI finds the source by its name when it appears,
    /// and connects again when it comes back.
    pub fn watch(&self, name: &str, mut on_picture: impl FnMut(Option<Picture>) -> bool) -> Result<(), String> {
        let name = CString::new(name).map_err(|_| "invalid NDI source name")?;
        let settings = RecvCreate {
            source: Source { name: name.as_ptr(), url: std::ptr::null() },
            color_format: RECV_COLOR_UYVY_BGRA,
            bandwidth: RECV_BANDWIDTH_HIGHEST,
            allow_video_fields: false,
            recv_name: std::ptr::null(),
        };
        // SAFETY: the layouts follow the NDI 6 header, and `name` outlives the receiver.
        let recv = unsafe {
            (self.sym::<unsafe extern "C" fn(*const RecvCreate) -> Handle>(b"NDIlib_recv_create_v3\0"))(&settings)
        };
        if recv.is_null() {
            return Err("NDIlib_recv_create_v3 failed".into());
        }
        let capture = self.sym::<unsafe extern "C" fn(Handle, *mut VideoFrame, *mut AudioFrame, *mut c_void, u32) -> c_int>(
            b"NDIlib_recv_capture_v3\0",
        );
        let free = self.sym::<unsafe extern "C" fn(Handle, *const VideoFrame)>(b"NDIlib_recv_free_video_v2\0");
        loop {
            let mut video: VideoFrame = unsafe { std::mem::zeroed() };
            // Without a place for them, NDI drops the sound and the metadata.
            let kind = unsafe { capture(recv, &mut video, std::ptr::null_mut(), std::ptr::null_mut(), 200) };
            let go_on = if kind == FRAME_TYPE_VIDEO && !video.data.is_null() && video.line_stride > 0 && video.yres > 0 {
                let stride = video.line_stride as usize;
                // SAFETY: NDI owns this many bytes until the frame is given back below.
                let data = unsafe { std::slice::from_raw_parts(video.data, stride * video.yres as usize) };
                on_picture(Some(Picture { width: video.xres as u32, height: video.yres as u32, fourcc: video.fourcc, stride, data }))
            } else {
                // A lost connection answers at once, not after the 200 ms.
                if kind != FRAME_TYPE_VIDEO && kind != 0 { std::thread::sleep(std::time::Duration::from_millis(20)); }
                on_picture(None)
            };
            if kind == FRAME_TYPE_VIDEO {
                unsafe { free(recv, &video) };
            }
            if !go_on { break; }
        }
        unsafe { (self.sym::<unsafe extern "C" fn(Handle)>(b"NDIlib_recv_destroy\0"))(recv) };
        Ok(())
    }
}

/// A picture of [`Ndi::watch`], still in NDI's memory: UYVY, or BGRA when the source has an alpha channel.
pub struct Picture<'a> {
    pub width: u32,
    pub height: u32,
    pub fourcc: u32,
    pub stride: usize,
    pub data: &'a [u8],
}

/// A frame from [`Ndi::receive`]. Timecodes are the sender's, in 100 ns units.
pub enum Received {
    /// Tightly packed pixels (RGBA, or RGBX for opaque sources).
    Video {
        timecode: i64,
        /// The frame rate reported by the sender, as numerator and denominator.
        rate: (i32, i32),
        width: u32,
        height: u32,
        fourcc: u32,
        pixels: Vec<u8>,
    },
    /// Planar float: channel c is planar[c * samples..(c + 1) * samples].
    Audio {
        timecode: i64,
        sample_rate: u32,
        channels: usize,
        samples: usize,
        planar: Vec<f32>,
    },
}

impl Drop for Ndi {
    fn drop(&mut self) {
        unsafe { (self.sym::<unsafe extern "C" fn()>(b"NDIlib_destroy\0"))() };
    }
}

pub struct Sender<'a> {
    ndi: &'a Ndi,
    handle: Handle,
    _name: CString,
}

impl Sender<'_> {
    /// Sends straight-alpha RGBA. Synchronous: NDI has copied the frame when this returns.
    pub fn send(&self, rgba: &[u8], width: u32, height: u32, rate: (i32, i32)) {
        assert_eq!(rgba.len(), (width * height * 4) as usize);
        let frame = VideoFrame {
            xres: width as c_int,
            yres: height as c_int,
            fourcc: FOURCC_RGBA,
            frame_rate_n: rate.0,
            frame_rate_d: rate.1,
            picture_aspect_ratio: width as f32 / height as f32,
            frame_format_type: PROGRESSIVE,
            timecode: TIMECODE_SYNTHESIZE,
            data: rgba.as_ptr() as *mut u8,
            line_stride: (width * 4) as c_int,
            metadata: std::ptr::null(),
            timestamp: 0,
        };
        unsafe {
            (self
                .ndi
                .sym::<unsafe extern "C" fn(Handle, *const VideoFrame)>(
                    b"NDIlib_send_send_video_v2\0",
                ))(self.handle, &frame)
        };
    }
}

impl Sender<'_> {
    /// Sends a frame from Renderer::read_ndi: UYVY, plus the alpha plane right after it when `alpha`.
    /// `timecode` is the frame's clock time in 100 ns units (FrameClock::due); its audio carries
    /// the same clock, so receivers line the two up. NDI's synthesized timecodes did not: on the
    /// church PC audio sent right after a frame came out 2.49 ms early.
    #[allow(clippy::too_many_arguments)]
    pub fn send_uyva(
        &self,
        data: &[u8],
        width: u32,
        height: u32,
        rate: (i32, i32),
        alpha: bool,
        timecode: i64,
    ) {
        let frame = uyva_frame(data, width, height, rate, alpha, timecode);
        unsafe {
            (self
                .ndi
                .sym::<unsafe extern "C" fn(Handle, *const VideoFrame)>(
                    b"NDIlib_send_send_video_v2\0",
                ))(self.handle, &frame)
        };
    }
}

/// An NDI video frame over `data` from Renderer::read_ndi (UYVY, then the alpha plane with `alpha`).
fn uyva_frame(
    data: &[u8],
    width: u32,
    height: u32,
    rate: (i32, i32),
    alpha: bool,
    timecode: i64,
) -> VideoFrame {
    let expected = (width * height * if alpha { 3 } else { 2 }) as usize;
    assert_eq!(data.len(), expected, "UYVA frame size");
    VideoFrame {
        xres: width as c_int,
        yres: height as c_int,
        fourcc: if alpha { FOURCC_UYVA } else { FOURCC_UYVY },
        frame_rate_n: rate.0,
        frame_rate_d: rate.1,
        picture_aspect_ratio: width as f32 / height as f32,
        frame_format_type: PROGRESSIVE,
        timecode,
        data: data.as_ptr() as *mut u8,
        line_stride: (width * 2) as c_int, // of the UYVY plane; the alpha plane follows at width bytes per row
        metadata: std::ptr::null(),
        timestamp: 0,
    }
}

impl Sender<'_> {
    /// Sends planar float audio (channel c at planar[c * samples..]), 48 kHz, stamped with the clock
    /// time of its first sample in 100 ns units (audio::Engine::block_timecode). Synchronous like the
    /// video sends.
    pub fn send_audio(&self, planar: &[f32], channels: usize, samples: usize, timecode: i64) {
        assert_eq!(planar.len(), channels * samples, "planar audio size");
        if samples == 0 {
            return;
        }
        let frame = AudioFrame {
            sample_rate: 48_000,
            no_channels: channels as c_int,
            no_samples: samples as c_int,
            timecode,
            fourcc: FOURCC_FLTP,
            data: planar.as_ptr() as *mut u8,
            channel_stride_in_bytes: (samples * 4) as c_int,
            metadata: std::ptr::null(),
            timestamp: 0,
        };
        unsafe {
            (self
                .ndi
                .sym::<unsafe extern "C" fn(Handle, *const AudioFrame)>(
                    b"NDIlib_send_send_audio_v3\0",
                ))(self.handle, &frame)
        };
    }
}

#[repr(C)]
struct TallyRaw {
    on_program: bool,
    on_preview: bool,
}

/// What receivers report about a source: how many are connected, and whether one shows it on its
/// program or preview bus (vMix, OBS and NDI Studio Monitor send tally back).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Tally {
    pub receivers: u32,
    pub program: bool,
    pub preview: bool,
}

impl Sender<'_> {
    /// The source's tally and receiver count now. Does not wait.
    pub fn tally(&self) -> Tally {
        let mut t = TallyRaw {
            on_program: false,
            on_preview: false,
        };
        let n = unsafe {
            (self
                .ndi
                .sym::<unsafe extern "C" fn(Handle, *mut TallyRaw, u32) -> bool>(
                    b"NDIlib_send_get_tally\0",
                ))(self.handle, &mut t, 0);
            (self.ndi.sym::<unsafe extern "C" fn(Handle, u32) -> c_int>(
                b"NDIlib_send_get_no_connections\0",
            ))(self.handle, 0)
        };
        Tally {
            receivers: n.max(0) as u32,
            program: t.on_program,
            preview: t.on_preview,
        }
    }
}

// SAFETY: an NDI sender instance may be used from any thread, one at a time; the core moves its
// senders to the thread that sends them and touches them nowhere else.
unsafe impl Send for Sender<'_> {}

impl Drop for Sender<'_> {
    fn drop(&mut self) {
        unsafe {
            (self
                .ndi
                .sym::<unsafe extern "C" fn(Handle)>(b"NDIlib_send_destroy\0"))(
                self.handle
            )
        };
    }
}
